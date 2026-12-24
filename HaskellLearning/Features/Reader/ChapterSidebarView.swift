import Foundation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Chapter Sidebar View (Pure-UIKit Recycled 120fps Opaque UICollectionView + Pinned Header)

public struct ChapterSidebarView: View {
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

    /// Parameter retained for backwards-compatible initializer parity;
    /// section navigation commits directly via `store.requestReaderScroll(chapterId:anchorId:)`.
    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        _ = selectedSectionId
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

        VStack(spacing: 0) {
            pinnedSearchHeader
            HairlineDivider()
            sidebarContentBody(groups: groups)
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

    // Pinned top header keeps `StudioSidebarSearchField` (Wave 36 pixel easter egg) &
    // `StudioLiquidFilterChipBar` (`全部 / 已收藏 / 未读`) cleanly above the pure-UIKit list.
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

    private func sidebarContentBody(groups: [PreparedSidebarStageGroup]) -> some View {
        ZStack {
            ChapterSidebarCollectionSlotView(
                groups: groups,
                selectionStore: selectionStore,
                palette: palette,
                fontScale: fontScale,
                isBoldText: legibilityWeight == .bold,
                reduceMotion: reduceMotion
            )
            .opacity(groups.isEmpty ? 0 : 1)
            .allowsHitTesting(!groups.isEmpty)

            if !repository.isCoreLoaded && groups.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入精读目录…")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 28)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground)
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

// MARK: - Isolated Keep-Alive Slot Wrapper (iPadOS 17 Hidden Isolation Without Invalidating Parent Body)

private struct ChapterSidebarCollectionSlotView: View {
    let groups: [PreparedSidebarStageGroup]
    let selectionStore: ChapterSidebarSelectionStore
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isBoldText: Bool
    let reduceMotion: Bool

    @Environment(AppStateStore.self) private var store

    var body: some View {
        ChapterSidebarCollectionViewRepresentable(
            groups: groups,
            selectionStore: selectionStore,
            palette: palette,
            fontScale: fontScale,
            isBoldText: isBoldText,
            reduceMotion: reduceMotion,
            isActiveWorkspace: store.activeMode == .reader
        )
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

// MARK: - Pure-UIKit Flat Row Model & Metrics (Zero SwiftUI Hosting Inside Cells!)

private enum ChapterSidebarFlatItem: Equatable {
    case stageHeader(id: String, stageLabel: String, countText: String, isFirstGroup: Bool)
    case chapter(PreparedSidebarChapterMeta)
    case section(chapterId: Int, section: PreparedSidebarSectionMeta, isFirstInChapter: Bool, isLastInChapter: Bool)
}

private struct ChapterSidebarLayoutConfig: Equatable {
    let viewportWidth: CGFloat
    let fontScale: ReaderFontScale
    let isBoldText: Bool
    let selectedChapterId: Int
    let expandedChapterId: Int?
}

private enum ChapterSidebarMetrics {
    static let numberBadgeFont: UIFont = UIFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
    static let chapterHorizontalInset: CGFloat = 8
    static let chapterRowBottomGap: CGFloat = 2
    static let sectionLeadingInset: CGFloat = 16
    static let sectionTrailingInset: CGFloat = 8
    static let sectionFirstTopGap: CGFloat = 2
    static let sectionBetweenGap: CGFloat = 2
    static let sectionLastBottomGap: CGFloat = 4

    static func stageHeaderFont(scale: ReaderFontScale) -> UIFont {
        ReaderUIKitTypography.font(baseSize: 12, weight: .semibold, scale: scale)
    }

    static func chapterTitleFont(scale: ReaderFontScale, isSelected: Bool, isBoldText: Bool) -> UIFont {
        let weight: UIFont.Weight = isBoldText ? .bold : (isSelected ? .semibold : .medium)
        return ReaderUIKitTypography.font(baseSize: 14, weight: weight, scale: scale)
    }

    static func sectionIndexFont(scale: ReaderFontScale) -> UIFont {
        ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
    }

    static func sectionTitleFont(scale: ReaderFontScale, isActive: Bool, isBoldText: Bool) -> UIFont {
        let weight: UIFont.Weight = isBoldText ? .bold : (isActive ? .semibold : .regular)
        return ReaderUIKitTypography.font(baseSize: 12.5, weight: weight, scale: scale)
    }

    static func numberBadgeWidth(for numberText: String) -> CGFloat {
        max(26, ceil(ReaderUIKitTypography.measureSingleLineWidth(numberText, font: numberBadgeFont) + 8))
    }

    static func statusBadgesWidth(isBookmarked: Bool, isCompleted: Bool) -> CGFloat {
        switch (isBookmarked, isCompleted) {
        case (true, true): return 12 + 5 + 14 // bookmark + 5pt gap + checkmark
        case (true, false): return 12
        case (false, true): return 14
        case (false, false): return 0
        }
    }

    static func stageHeaderHeight(isFirstGroup: Bool, fontScale: ReaderFontScale) -> CGFloat {
        let topPad: CGFloat = isFirstGroup ? 6 : 14
        let bottomPad: CGFloat = 6
        let lineH = ceil(stageHeaderFont(scale: fontScale).lineHeight)
        return ceil(topPad + lineH + bottomPad)
    }

    static func chapterRowHeight(
        meta: PreparedSidebarChapterMeta,
        cardWidth: CGFloat,
        fontScale: ReaderFontScale,
        isSelected: Bool,
        isBoldText: Bool,
        isBookmarked: Bool,
        isCompleted: Bool
    ) -> CGFloat {
        let badgeW = numberBadgeWidth(for: meta.numberText)
        let hasChevron = isSelected && meta.hasSections
        let trailingW: CGFloat = hasChevron ? (4 + EditorialMetrics.minTapTarget) : 9
        let statusW = statusBadgesWidth(isBookmarked: isBookmarked, isCompleted: isCompleted)
        let statusGap: CGFloat = statusW > 0 ? 8 : 0
        let titleMaxW = max(60, cardWidth - 9 - badgeW - 8 - statusGap - statusW - trailingW)

        let font = chapterTitleFont(scale: fontScale, isSelected: isSelected, isBoldText: isBoldText)
        let lineSpacing: CGFloat = 1.5
        let maxTwoLines = ceil(font.lineHeight * 2 + lineSpacing)
        let measured = ReaderUIKitTypography.measurePlainHeight(
            meta.title,
            font: font,
            maxWidth: titleMaxW,
            lineSpacing: lineSpacing
        )
        let titleH = min(maxTwoLines, max(ceil(font.lineHeight), measured))
        return max(EditorialMetrics.minTapTarget, ceil(titleH + 16))
    }

    static func sectionRowHeight(
        section: PreparedSidebarSectionMeta,
        cardWidth: CGFloat,
        fontScale: ReaderFontScale,
        isActive: Bool,
        isBoldText: Bool
    ) -> CGFloat {
        let idxFont = sectionIndexFont(scale: fontScale)
        let idxW = max(16, ceil(ReaderUIKitTypography.measureSingleLineWidth(section.indexText, font: idxFont)))
        let titleMaxW = max(60, cardWidth - 8 - 2.5 - 7 - idxW - 7 - 8)
        let font = sectionTitleFont(scale: fontScale, isActive: isActive, isBoldText: isBoldText)
        let lineSpacing = 1.5 * fontScale.scaleMultiplier
        let maxTwoLines = ceil(font.lineHeight * 2 + lineSpacing)
        let measured = ReaderUIKitTypography.measurePlainHeight(
            section.cleanTitle,
            font: font,
            maxWidth: titleMaxW,
            lineSpacing: lineSpacing
        )
        let titleH = min(maxTwoLines, max(ceil(font.lineHeight), measured))
        return max(EditorialMetrics.minTapTarget, ceil(titleH + 14))
    }
}

// MARK: - Custom O(1) Precomputed-Frame Sidebar Layout (Zero Self-Sizing Overhead)

private final class ChapterSidebarCollectionLayout: UICollectionViewLayout {
    private var items: [ChapterSidebarFlatItem] = []
    private var config = ChapterSidebarLayoutConfig(
        viewportWidth: 0,
        fontScale: .standard,
        isBoldText: false,
        selectedChapterId: 1,
        expandedChapterId: 1
    )
    private var isCompletedLookup: (Int) -> Bool = { _ in false }
    private var isBookmarkedLookup: (Int) -> Bool = { _ in false }
    private var activeSectionLookup: (Int) -> String? = { _ in nil }

    private var itemFrames: [CGRect] = []
    private var cachedAttributes: [UICollectionViewLayoutAttributes] = []
    private var chapterFrameById: [Int: CGRect] = [:]
    private(set) var totalContentHeight: CGFloat = 0
    private var lastPreparedWidth: CGFloat = 0

    func update(
        items: [ChapterSidebarFlatItem],
        config: ChapterSidebarLayoutConfig,
        isCompleted: @escaping (Int) -> Bool,
        isBookmarked: @escaping (Int) -> Bool,
        activeSectionId: @escaping (Int) -> String?
    ) {
        self.items = items
        self.config = config
        self.isCompletedLookup = isCompleted
        self.isBookmarkedLookup = isBookmarked
        self.activeSectionLookup = activeSectionId
        rebuildGeometry()
    }

    func frameForChapter(id: Int) -> CGRect? {
        chapterFrameById[id]
    }

    private func rebuildGeometry() {
        let viewportW = config.viewportWidth > 1 ? config.viewportWidth : (collectionView?.bounds.width ?? 0)
        guard viewportW > 1, !items.isEmpty else {
            itemFrames.removeAll(keepingCapacity: true)
            cachedAttributes.removeAll(keepingCapacity: true)
            chapterFrameById.removeAll(keepingCapacity: true)
            totalContentHeight = 0
            lastPreparedWidth = viewportW
            return
        }

        lastPreparedWidth = viewportW
        let count = items.count
        itemFrames.removeAll(keepingCapacity: true)
        cachedAttributes.removeAll(keepingCapacity: true)
        chapterFrameById.removeAll(keepingCapacity: true)
        itemFrames.reserveCapacity(count)
        cachedAttributes.reserveCapacity(count)

        let chapterCardW = max(120, viewportW - ChapterSidebarMetrics.chapterHorizontalInset * 2)
        let sectionCardW = max(100, viewportW - ChapterSidebarMetrics.sectionLeadingInset - ChapterSidebarMetrics.sectionTrailingInset)

        var cursorY: CGFloat = 0
        for i in 0..<count {
            let item = items[i]
            let frame: CGRect

            switch item {
            case .stageHeader(_, _, _, let isFirstGroup):
                let h = ChapterSidebarMetrics.stageHeaderHeight(
                    isFirstGroup: isFirstGroup,
                    fontScale: config.fontScale
                )
                frame = CGRect(x: 0, y: cursorY, width: viewportW, height: h)
                cursorY += h

            case .chapter(let meta):
                let isSelected = (meta.id == config.selectedChapterId)
                let h = ChapterSidebarMetrics.chapterRowHeight(
                    meta: meta,
                    cardWidth: chapterCardW,
                    fontScale: config.fontScale,
                    isSelected: isSelected,
                    isBoldText: config.isBoldText,
                    isBookmarked: isBookmarkedLookup(meta.id),
                    isCompleted: isCompletedLookup(meta.id)
                )
                frame = CGRect(x: 0, y: cursorY, width: viewportW, height: h)
                chapterFrameById[meta.id] = frame
                cursorY += h + ChapterSidebarMetrics.chapterRowBottomGap

            case .section(let chapterId, let section, let isFirst, let isLast):
                if isFirst {
                    cursorY += ChapterSidebarMetrics.sectionFirstTopGap
                }
                let isActive = (activeSectionLookup(chapterId) == section.id)
                let h = ChapterSidebarMetrics.sectionRowHeight(
                    section: section,
                    cardWidth: sectionCardW,
                    fontScale: config.fontScale,
                    isActive: isActive,
                    isBoldText: config.isBoldText
                )
                frame = CGRect(x: 0, y: cursorY, width: viewportW, height: h)
                cursorY += h + (isLast ? ChapterSidebarMetrics.sectionLastBottomGap : ChapterSidebarMetrics.sectionBetweenGap)
            }

            itemFrames.append(frame)
            let attr = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
            attr.frame = frame
            cachedAttributes.append(attr)
        }

        totalContentHeight = ceil(cursorY)
    }

    override func prepare() {
        super.prepare()
        guard let cv = collectionView, cv.bounds.width > 1 else { return }
        if abs(cv.bounds.width - lastPreparedWidth) > 0.5 {
            config = ChapterSidebarLayoutConfig(
                viewportWidth: cv.bounds.width,
                fontScale: config.fontScale,
                isBoldText: config.isBoldText,
                selectedChapterId: config.selectedChapterId,
                expandedChapterId: config.expandedChapterId
            )
            rebuildGeometry()
        } else if itemFrames.count != items.count {
            rebuildGeometry()
        }
    }

    override var collectionViewContentSize: CGSize {
        let w = collectionView?.bounds.width ?? lastPreparedWidth
        return CGSize(width: max(0, w), height: totalContentHeight)
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard !cachedAttributes.isEmpty else { return nil }
        let startIdx = lowerBoundIndex(forY: rect.minY)
        guard startIdx < cachedAttributes.count else { return [] }

        var visible: [UICollectionViewLayoutAttributes] = []
        visible.reserveCapacity(18)
        for i in startIdx..<cachedAttributes.count {
            let frame = itemFrames[i]
            if frame.minY > rect.maxY { break }
            if frame.maxY >= rect.minY,
               let copied = cachedAttributes[i].copy() as? UICollectionViewLayoutAttributes {
                visible.append(copied)
            }
        }
        return visible
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.section == 0,
              indexPath.item >= 0,
              indexPath.item < cachedAttributes.count else {
            return nil
        }
        return cachedAttributes[indexPath.item].copy() as? UICollectionViewLayoutAttributes
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        abs(newBounds.width - lastPreparedWidth) > 0.5
    }

    private func lowerBoundIndex(forY targetY: CGFloat) -> Int {
        var lo = 0
        var hi = itemFrames.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if itemFrames[mid].maxY < targetY {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo
    }
}

// MARK: - Pure-UIKit Recycled Opaque Cells (Zero Auto Layout, Zero UIHostingConfiguration)

private class ChapterSidebarBaseCell: UICollectionViewCell {
    var currentIsDark: Bool = false
    var currentIsHighContrast: Bool = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        contentView.isOpaque = true
        clipsToBounds = true
        contentView.clipsToBounds = true
        shouldGroupAccessibilityChildren = false

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: ChapterSidebarBaseCell, previous: UITraitCollection) in
            let isLiveToggle = (previous.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previous.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previous.accessibilityContrast
                )
            guard isLiveToggle else { return }
            let nextDark = (self.traitCollection.userInterfaceStyle == .dark)
            let nextHC = (self.traitCollection.accessibilityContrast == .high)
            self.currentIsDark = nextDark
            self.currentIsHighContrast = nextHC
            self.applyTheme(isDark: nextDark, isHighContrast: nextHC)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        layoutAttributes
    }

    func applyTheme(isDark: Bool, isHighContrast: Bool) {}
}

// MARK: 1. Stage Header Cell

private final class ChapterSidebarStageHeaderCell: ChapterSidebarBaseCell {
    static let reuseId = "sidebar.stageHeader"

    private let titleLabel = UILabel()
    private var isFirstGroup: Bool = true
    private var currentFontScale: ReaderFontScale = .standard

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isOpaque = true
        titleLabel.accessibilityTraits = [.header, .staticText]
        contentView.addSubview(titleLabel)
    }

    func configure(
        stageLabel: String,
        isFirstGroup: Bool,
        fontScale: ReaderFontScale,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        self.isFirstGroup = isFirstGroup
        self.currentFontScale = fontScale
        self.currentIsDark = isDark
        self.currentIsHighContrast = isHighContrast

        if titleLabel.text != stageLabel {
            titleLabel.text = stageLabel
        }
        titleLabel.font = ChapterSidebarMetrics.stageHeaderFont(scale: fontScale)
        applyTheme(isDark: isDark, isHighContrast: isHighContrast)
        setNeedsLayout()
    }

    override func applyTheme(isDark: Bool, isHighContrast: Bool) {
        let colors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
        backgroundColor = colors.sidebarBackground
        contentView.backgroundColor = colors.sidebarBackground
        titleLabel.backgroundColor = colors.sidebarBackground
        titleLabel.textColor = colors.mutedInk
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let topPad: CGFloat = isFirstGroup ? 6 : 14
        let lineH = ceil(titleLabel.font.lineHeight)
        titleLabel.frame = CGRect(
            x: 14,
            y: topPad,
            width: max(20, contentView.bounds.width - 28),
            height: lineH
        )
    }
}

// MARK: 2. Chapter Row Cell (Opaque Card + Selection Rail + 44×44pt Chevron + Status Badges)

private final class ChapterSidebarChapterCell: ChapterSidebarBaseCell {
    static let reuseId = "sidebar.chapterRow"

    private static let bookmarkSymbol: UIImage? = UIImage(
        systemName: "bookmark.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
    )
    private static let completedSymbol: UIImage? = UIImage(
        systemName: "checkmark.circle.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
    )
    private static let chevronSymbol: UIImage? = UIImage(
        systemName: "chevron.right",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
    )

    private let cardBgView = UIView()
    private let selectionRailLayer = CALayer()
    private let selectionPulseLayer = CALayer()
    private let numberBadgeView = UIView()
    private let numberLabel = UILabel()
    private let titleLabel = UILabel()
    private let bookmarkIconView = UIImageView()
    private let completedIconView = UIImageView()
    private let chevronButton = UIButton(type: .custom)
    private let chevronIconView = UIImageView()

    private(set) var currentChapterId: Int = -1
    private var currentTitle: String = ""
    private var currentNumberText: String = ""
    private var currentIsSelected: Bool = false
    private var currentIsExpanded: Bool = false
    private var currentHasSections: Bool = false
    private var currentIsBookmarked: Bool = false
    private var currentIsCompleted: Bool = false
    private var currentFontScale: ReaderFontScale = .standard
    private var currentIsBoldText: Bool = false
    private var onToggleExpand: (() -> Void)?

    var cardHighlightFrame: CGRect {
        CGRect(
            x: ChapterSidebarMetrics.chapterHorizontalInset,
            y: 0,
            width: max(0, contentView.bounds.width - ChapterSidebarMetrics.chapterHorizontalInset * 2),
            height: contentView.bounds.height
        )
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        cardBgView.isOpaque = true
        cardBgView.isUserInteractionEnabled = false
        cardBgView.layer.cornerRadius = StudioRadius.sm
        cardBgView.layer.cornerCurve = .continuous
        cardBgView.isHidden = true
        contentView.addSubview(cardBgView)

        selectionRailLayer.cornerRadius = 1.25
        selectionRailLayer.cornerCurve = .continuous
        selectionRailLayer.opacity = 0
        contentView.layer.addSublayer(selectionRailLayer)

        selectionPulseLayer.cornerRadius = 9
        selectionPulseLayer.cornerCurve = .continuous
        selectionPulseLayer.opacity = 0
        contentView.layer.addSublayer(selectionPulseLayer)

        numberBadgeView.isOpaque = true
        numberBadgeView.isUserInteractionEnabled = false
        numberBadgeView.layer.cornerRadius = StudioRadius.xs
        numberBadgeView.layer.cornerCurve = .continuous
        contentView.addSubview(numberBadgeView)

        numberLabel.font = ChapterSidebarMetrics.numberBadgeFont
        numberLabel.textAlignment = .center
        numberLabel.numberOfLines = 1
        numberLabel.isOpaque = true
        numberLabel.isAccessibilityElement = false
        numberBadgeView.addSubview(numberLabel)

        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isOpaque = true
        titleLabel.isUserInteractionEnabled = false
        contentView.addSubview(titleLabel)

        bookmarkIconView.image = Self.bookmarkSymbol
        bookmarkIconView.contentMode = .scaleAspectFit
        bookmarkIconView.isHidden = true
        bookmarkIconView.isUserInteractionEnabled = false
        bookmarkIconView.isAccessibilityElement = false
        contentView.addSubview(bookmarkIconView)

        completedIconView.image = Self.completedSymbol
        completedIconView.contentMode = .scaleAspectFit
        completedIconView.isHidden = true
        completedIconView.isUserInteractionEnabled = false
        completedIconView.isAccessibilityElement = false
        contentView.addSubview(completedIconView)

        chevronButton.isHidden = true
        chevronButton.addTarget(self, action: #selector(handleChevronTap), for: .touchUpInside)
        chevronButton.addTarget(self, action: #selector(handleChevronTouchDown), for: .touchDown)
        chevronButton.addTarget(
            self,
            action: #selector(handleChevronTouchUp),
            for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]
        )
        contentView.addSubview(chevronButton)

        chevronIconView.image = Self.chevronSymbol
        chevronIconView.contentMode = .center
        chevronIconView.isUserInteractionEnabled = false
        chevronIconView.isAccessibilityElement = false
        chevronButton.addSubview(chevronIconView)
    }

    override var isHighlighted: Bool {
        didSet {
            contentView.alpha = isHighlighted ? 0.78 : 1.0
        }
    }

    func configure(
        meta: PreparedSidebarChapterMeta,
        isSelected: Bool,
        isExpanded: Bool,
        isBookmarked: Bool,
        isCompleted: Bool,
        fontScale: ReaderFontScale,
        isBoldText: Bool,
        isDark: Bool,
        isHighContrast: Bool,
        reduceMotion: Bool,
        animateSelectionPulse: Bool,
        onToggleExpand: @escaping () -> Void
    ) {
        let wasSelected = currentIsSelected && (currentChapterId == meta.id)
        let wasExpanded = currentIsExpanded && (currentChapterId == meta.id)

        currentChapterId = meta.id
        currentTitle = meta.title
        currentNumberText = meta.numberText
        currentIsSelected = isSelected
        currentIsExpanded = isExpanded
        currentHasSections = meta.hasSections
        currentIsBookmarked = isBookmarked
        currentIsCompleted = isCompleted
        currentFontScale = fontScale
        currentIsBoldText = isBoldText
        currentIsDark = isDark
        currentIsHighContrast = isHighContrast
        self.onToggleExpand = onToggleExpand

        if numberLabel.text != meta.numberText {
            numberLabel.text = meta.numberText
        }

        let showChevron = isSelected && meta.hasSections
        chevronButton.isHidden = !showChevron
        let targetTransform = isExpanded ? CGAffineTransform(rotationAngle: .pi * 0.5) : .identity
        if !reduceMotion && wasSelected && showChevron && wasExpanded != isExpanded {
            UIView.animate(withDuration: 0.16, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.chevronIconView.transform = targetTransform
            }
        } else {
            chevronIconView.transform = targetTransform
        }
        chevronButton.accessibilityLabel = isExpanded ? "折叠本章小节目录" : "展开本章小节目录"

        bookmarkIconView.isHidden = !isBookmarked
        completedIconView.isHidden = !isCompleted
        cardBgView.isHidden = !isSelected

        // Accessibility: expose chapter summary + status clearly
        var summaryParts = [meta.accessibilitySummary]
        if isBookmarked { summaryParts.append("已收藏") }
        if isCompleted { summaryParts.append("已精读") }
        titleLabel.accessibilityLabel = summaryParts.joined(separator: "，")
        titleLabel.accessibilityHint = "轻点阅读本章，长按或右键打开章节操作菜单"
        titleLabel.accessibilityTraits = isSelected ? [.button, .selected] : [.button]

        applyTheme(isDark: isDark, isHighContrast: isHighContrast)
        setNeedsLayout()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionRailLayer.opacity = isSelected ? 1.0 : 0.0
        CATransaction.commit()

        if animateSelectionPulse && isSelected && !reduceMotion {
            triggerSelectionPulse()
        }
    }

    private func triggerSelectionPulse() {
        selectionRailLayer.removeAllAnimations()
        let scaleY = CABasicAnimation(keyPath: "transform.scale.y")
        scaleY.fromValue = 0.25
        scaleY.toValue = 1.0
        scaleY.duration = 0.24
        scaleY.timingFunction = CAMediaTimingFunction(name: .easeOut)
        selectionRailLayer.add(scaleY, forKey: "railBloom")

        selectionPulseLayer.removeAllAnimations()
        let pulseScale = CABasicAnimation(keyPath: "transform.scale")
        pulseScale.fromValue = 0.65
        pulseScale.toValue = 1.65
        pulseScale.duration = 0.30
        pulseScale.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let pulseOpacity = CAKeyframeAnimation(keyPath: "opacity")
        pulseOpacity.values = [0.0, 0.34, 0.0]
        pulseOpacity.keyTimes = [0.0, 0.30, 1.0]
        pulseOpacity.duration = 0.30

        let group = CAAnimationGroup()
        group.animations = [pulseScale, pulseOpacity]
        group.duration = 0.30
        selectionPulseLayer.add(group, forKey: "selectPulse")
    }

    override func applyTheme(isDark: Bool, isHighContrast: Bool) {
        let colors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
        let selectedFill = SidebarOpaqueColors.selectedRowUIColor(isDark: isDark, isHighContrast: isHighContrast)
        let rowBg = currentIsSelected ? selectedFill : colors.sidebarBackground
        let accentFg = isDark ? colors.canvas : .white

        backgroundColor = colors.sidebarBackground
        contentView.backgroundColor = colors.sidebarBackground
        cardBgView.backgroundColor = selectedFill

        let badgeBg: UIColor
        let badgeFg: UIColor
        if currentIsSelected {
            badgeBg = colors.accent
            badgeFg = accentFg
        } else if currentIsCompleted {
            badgeBg = SidebarOpaqueColors.completedBadgeUIColor(isDark: isDark, isHighContrast: isHighContrast)
            badgeFg = colors.jade
        } else {
            badgeBg = colors.linen
            badgeFg = colors.mutedInk
        }
        numberBadgeView.backgroundColor = badgeBg
        numberLabel.backgroundColor = badgeBg
        numberLabel.textColor = badgeFg

        let titleFont = ChapterSidebarMetrics.chapterTitleFont(
            scale: currentFontScale,
            isSelected: currentIsSelected,
            isBoldText: currentIsBoldText
        )
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 1.5
        paragraph.lineBreakMode = .byTruncatingTail
        titleLabel.backgroundColor = rowBg
        titleLabel.attributedText = NSAttributedString(
            string: currentTitle,
            attributes: [
                .font: titleFont,
                .foregroundColor: currentIsSelected ? colors.accent : colors.ink,
                .paragraphStyle: paragraph
            ]
        )

        bookmarkIconView.tintColor = colors.pitfallAccent
        completedIconView.tintColor = colors.jade
        chevronIconView.tintColor = colors.accent

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionRailLayer.backgroundColor = colors.accent.cgColor
        selectionPulseLayer.backgroundColor = colors.accent.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        selectionRailLayer.removeAllAnimations()
        selectionPulseLayer.removeAllAnimations()
        contentView.alpha = 1.0
        chevronButton.alpha = 1.0
        onToggleExpand = nil
    }

    @objc private func handleChevronTap() {
        onToggleExpand?()
    }

    @objc private func handleChevronTouchDown() {
        chevronButton.alpha = 0.72
    }

    @objc private func handleChevronTouchUp() {
        chevronButton.alpha = 1.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let boundsW = contentView.bounds.width
        let boundsH = contentView.bounds.height
        let cardX = ChapterSidebarMetrics.chapterHorizontalInset
        let cardW = max(0, boundsW - cardX * 2)
        let cardFrame = CGRect(x: cardX, y: 0, width: cardW, height: boundsH)

        cardBgView.frame = cardFrame

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let railX = cardX + 2.5
        let railY = floor((boundsH - 18) * 0.5)
        selectionRailLayer.frame = CGRect(x: railX, y: railY, width: 2.5, height: 18)
        selectionPulseLayer.frame = CGRect(x: railX - 7.75, y: floor((boundsH - 18) * 0.5), width: 18, height: 18)
        CATransaction.commit()

        let badgeW = ChapterSidebarMetrics.numberBadgeWidth(for: currentNumberText)
        let badgeH: CGFloat = 24
        let badgeX = cardX + 9
        let badgeY = floor((boundsH - badgeH) * 0.5)
        numberBadgeView.frame = CGRect(x: badgeX, y: badgeY, width: badgeW, height: badgeH)
        numberLabel.frame = numberBadgeView.bounds.insetBy(dx: 4, dy: 0)

        let showChevron = !chevronButton.isHidden
        var trailingCursor = cardFrame.maxX
        if showChevron {
            let btnSize = EditorialMetrics.minTapTarget
            let btnX = cardFrame.maxX - btnSize
            let btnY = floor((boundsH - btnSize) * 0.5)
            chevronButton.frame = CGRect(x: btnX, y: btnY, width: btnSize, height: btnSize)
            // Set bounds + center (never frame) so 90° rotation transform preserves exact 1:1 SF Symbol aspect ratio!
            chevronIconView.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
            chevronIconView.center = CGPoint(x: btnSize * 0.5, y: btnSize * 0.5)
            trailingCursor = btnX - 4
        } else {
            trailingCursor = cardFrame.maxX - 9
        }

        if !completedIconView.isHidden {
            let iconSize: CGFloat = 14
            completedIconView.frame = CGRect(
                x: trailingCursor - iconSize,
                y: floor((boundsH - iconSize) * 0.5),
                width: iconSize,
                height: iconSize
            )
            trailingCursor = completedIconView.frame.minX - (bookmarkIconView.isHidden ? 8 : 5)
        }

        if !bookmarkIconView.isHidden {
            let iconW: CGFloat = 12
            let iconH: CGFloat = 13
            bookmarkIconView.frame = CGRect(
                x: trailingCursor - iconW,
                y: floor((boundsH - iconH) * 0.5),
                width: iconW,
                height: iconH
            )
            trailingCursor = bookmarkIconView.frame.minX - 8
        }

        let titleX = badgeX + badgeW + 8
        let titleW = max(20, trailingCursor - titleX)
        titleLabel.frame = CGRect(x: titleX, y: 8, width: titleW, height: max(20, boundsH - 16))
    }
}

// MARK: 3. Section Row Cell (Opaque Fill + Leading Rail + Mono Index + Pre-Parsed Inline Markdown)

private final class ChapterSidebarSectionCell: ChapterSidebarBaseCell {
    static let reuseId = "sidebar.sectionRow"

    private let cardBgView = UIView()
    private let railLayer = CALayer()
    private let indexLabel = UILabel()
    private let titleLabel = UILabel()

    private(set) var currentChapterId: Int = -1
    private(set) var currentSectionId: String = ""
    private var currentSection: PreparedSidebarSectionMeta?
    private var currentIsActive: Bool = false
    private var currentFontScale: ReaderFontScale = .standard
    private var currentIsBoldText: Bool = false

    override init(frame: CGRect) {
        super.init(frame: frame)

        cardBgView.isOpaque = true
        cardBgView.isUserInteractionEnabled = false
        cardBgView.layer.cornerRadius = StudioRadius.sm
        cardBgView.layer.cornerCurve = .continuous
        cardBgView.isHidden = true
        contentView.addSubview(cardBgView)

        railLayer.cornerCurve = .continuous
        contentView.layer.addSublayer(railLayer)

        indexLabel.numberOfLines = 1
        indexLabel.isOpaque = true
        indexLabel.isAccessibilityElement = false
        contentView.addSubview(indexLabel)

        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isOpaque = true
        titleLabel.isUserInteractionEnabled = false
        contentView.addSubview(titleLabel)
    }

    override var isHighlighted: Bool {
        didSet {
            contentView.alpha = isHighlighted ? 0.78 : 1.0
        }
    }

    func configure(
        chapterId: Int,
        section: PreparedSidebarSectionMeta,
        isActive: Bool,
        fontScale: ReaderFontScale,
        isBoldText: Bool,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        currentChapterId = chapterId
        currentSectionId = section.id
        currentSection = section
        currentIsActive = isActive
        currentFontScale = fontScale
        currentIsBoldText = isBoldText
        currentIsDark = isDark
        currentIsHighContrast = isHighContrast

        if indexLabel.text != section.indexText {
            indexLabel.text = section.indexText
        }
        cardBgView.isHidden = !isActive

        isAccessibilityElement = true
        accessibilityLabel = section.accessibilityLabel
        accessibilityHint = "轻点跳转至正文对应小节"
        accessibilityTraits = isActive ? [.button, .selected] : [.button]

        applyTheme(isDark: isDark, isHighContrast: isHighContrast)
        setNeedsLayout()
    }

    override func applyTheme(isDark: Bool, isHighContrast: Bool) {
        let colors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
        let activeFill = SidebarOpaqueColors.activeSectionUIColor(isDark: isDark, isHighContrast: isHighContrast)
        let rowBg = currentIsActive ? activeFill : colors.sidebarBackground
        let inactiveRail = SidebarOpaqueColors.inactiveSectionRailUIColor(isDark: isDark, isHighContrast: isHighContrast)

        backgroundColor = colors.sidebarBackground
        contentView.backgroundColor = colors.sidebarBackground
        cardBgView.backgroundColor = activeFill

        let idxFont = ChapterSidebarMetrics.sectionIndexFont(scale: currentFontScale)
        indexLabel.font = idxFont
        indexLabel.backgroundColor = rowBg
        indexLabel.textColor = currentIsActive ? colors.accent : colors.mutedInk

        let titleFont = ChapterSidebarMetrics.sectionTitleFont(
            scale: currentFontScale,
            isActive: currentIsActive,
            isBoldText: currentIsBoldText
        )
        let titleColor = currentIsActive ? colors.accent : colors.secondaryInk
        let lineSpacing = 1.5 * currentFontScale.scaleMultiplier
        titleLabel.backgroundColor = rowBg

        if let section = currentSection {
            if section.hasInlineMarkdown {
                let codeFont = ReaderUIKitTypography.codeFont(baseSize: 11.5, weight: .medium, scale: currentFontScale)
                let attr = ReaderUIKitTypography.nsAttributedString(
                    from: section.attributedTitle,
                    baseFont: titleFont,
                    baseColor: titleColor,
                    inlineCodeFont: codeFont,
                    inlineCodeColor: currentIsActive ? colors.accent : colors.inlineCodeInk,
                    lineSpacing: lineSpacing
                )
                titleLabel.attributedText = attr
                titleLabel.lineBreakMode = .byTruncatingTail
            } else {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineSpacing = lineSpacing
                paragraph.lineBreakMode = .byTruncatingTail
                titleLabel.attributedText = NSAttributedString(
                    string: section.cleanTitle,
                    attributes: [
                        .font: titleFont,
                        .foregroundColor: titleColor,
                        .paragraphStyle: paragraph
                    ]
                )
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        railLayer.backgroundColor = currentIsActive ? colors.accent.cgColor : inactiveRail.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        contentView.alpha = 1.0
        currentSection = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let boundsW = contentView.bounds.width
        let boundsH = contentView.bounds.height
        let cardX = ChapterSidebarMetrics.sectionLeadingInset
        let cardW = max(0, boundsW - cardX - ChapterSidebarMetrics.sectionTrailingInset)
        cardBgView.frame = CGRect(x: cardX, y: 0, width: cardW, height: boundsH)

        let railW: CGFloat = currentIsActive ? 2.5 : 1.5
        let railH: CGFloat = 18
        let railX = cardX + 8
        let railY = floor((boundsH - railH) * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        railLayer.frame = CGRect(x: railX, y: railY, width: railW, height: railH)
        railLayer.cornerRadius = railW * 0.5
        CATransaction.commit()

        let idxFont = indexLabel.font ?? ChapterSidebarMetrics.sectionIndexFont(scale: currentFontScale)
        let idxW = max(16, ceil(ReaderUIKitTypography.measureSingleLineWidth(indexLabel.text ?? "", font: idxFont)))
        let idxH = ceil(idxFont.lineHeight)
        let idxX = cardX + 8 + 2.5 + 7
        indexLabel.frame = CGRect(x: idxX, y: floor((boundsH - idxH) * 0.5), width: idxW, height: idxH)

        let titleX = idxX + idxW + 7
        let titleW = max(20, cardBgView.frame.maxX - 8 - titleX)
        titleLabel.frame = CGRect(x: titleX, y: 7, width: titleW, height: max(20, boundsH - 14))
    }
}

// MARK: - Persistent Pure-UIKit Sidebar UICollectionView Representable

private final class ChapterSidebarCollectionView: UICollectionView {
    var onBoundsReady: (() -> Void)?
    private var lastReportedSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastReportedSize && bounds.width > 60 && bounds.height > 60 {
            lastReportedSize = bounds.size
            onBoundsReady?()
        }
    }
}

private struct ChapterSidebarCollectionViewRepresentable: UIViewRepresentable {
    let groups: [PreparedSidebarStageGroup]
    let selectionStore: ChapterSidebarSelectionStore
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isBoldText: Bool
    let reduceMotion: Bool
    let isActiveWorkspace: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ChapterSidebarCollectionView {
        let layout = ChapterSidebarCollectionLayout()
        let cv = ChapterSidebarCollectionView(frame: .zero, collectionViewLayout: layout)
        cv.selfSizingInvalidation = .disabled
        cv.isOpaque = true
        cv.backgroundColor = UIColor(palette.sidebarBackground)
        cv.alwaysBounceVertical = true
        cv.showsVerticalScrollIndicator = true
        cv.showsHorizontalScrollIndicator = false
        cv.delaysContentTouches = false
        cv.canCancelContentTouches = true
        cv.keyboardDismissMode = .interactive
        cv.contentInset = UIEdgeInsets(top: 4, left: 0, bottom: 24, right: 0)

        cv.register(
            ChapterSidebarStageHeaderCell.self,
            forCellWithReuseIdentifier: ChapterSidebarStageHeaderCell.reuseId
        )
        cv.register(
            ChapterSidebarChapterCell.self,
            forCellWithReuseIdentifier: ChapterSidebarChapterCell.reuseId
        )
        cv.register(
            ChapterSidebarSectionCell.self,
            forCellWithReuseIdentifier: ChapterSidebarSectionCell.reuseId
        )

        let coordinator = context.coordinator
        coordinator.attach(to: cv, layout: layout)
        cv.dataSource = coordinator
        cv.delegate = coordinator
        coordinator.applyUpdate(from: self, isInitialMount: true)
        return cv
    }

    func updateUIView(_ uiView: ChapterSidebarCollectionView, context: Context) {
        context.coordinator.applyUpdate(from: self, isInitialMount: false)
    }

    static func dismantleUIView(_ uiView: ChapterSidebarCollectionView, coordinator: Coordinator) {
        uiView.onBoundsReady = nil
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegate {
        private var parent: ChapterSidebarCollectionViewRepresentable
        private weak var collectionView: ChapterSidebarCollectionView?
        private weak var layout: ChapterSidebarCollectionLayout?

        private var flatItems: [ChapterSidebarFlatItem] = []
        private var lastGroups: [PreparedSidebarStageGroup] = []
        private var lastFontScale: ReaderFontScale
        private var lastIsBoldText: Bool
        private var lastPalettePolarity: (isDark: Bool, isHighContrast: Bool)?
        private var pendingPulseChapterId: Int?
        private var pendingScrollChapterId: Int?

        init(parent: ChapterSidebarCollectionViewRepresentable) {
            self.parent = parent
            self.lastFontScale = parent.fontScale
            self.lastIsBoldText = parent.isBoldText
            super.init()
        }

        func attach(to cv: ChapterSidebarCollectionView, layout: ChapterSidebarCollectionLayout) {
            self.collectionView = cv
            self.layout = layout
            parent.selectionStore.scrollHelper.scrollView = cv
            cv.onBoundsReady = { [weak self] in
                guard let self, let pendingId = self.pendingScrollChapterId else { return }
                self.pendingScrollChapterId = nil
                self.scrollChapterIntoViewIfNeeded(chapterId: pendingId)
            }

            parent.selectionStore.onSelectionOrExpansionChanged = { [weak self] changedChapterIds, expansionChanged, animated, pulseChapterId in
                self?.handleSelectionOrExpansionChange(
                    changedChapterIds: changedChapterIds,
                    expansionChanged: expansionChanged,
                    animated: animated,
                    pulseChapterId: pulseChapterId
                )
            }
            parent.selectionStore.onStatusesChanged = { [weak self] changedChapterIds in
                self?.handleStatusesChanged(changedChapterIds)
            }
            parent.selectionStore.onActiveSectionChanged = { [weak self] chapterId, oldSectionId, newSectionId in
                self?.handleActiveSectionChanged(chapterId: chapterId, oldSectionId: oldSectionId, newSectionId: newSectionId)
            }
            parent.selectionStore.onScrollToChapterRequested = { [weak self] chapterId in
                self?.scrollChapterIntoViewIfNeeded(chapterId: chapterId)
            }
        }

        func detach() {
            parent.selectionStore.onSelectionOrExpansionChanged = nil
            parent.selectionStore.onStatusesChanged = nil
            parent.selectionStore.onActiveSectionChanged = nil
            parent.selectionStore.onScrollToChapterRequested = nil
        }

        private func resolvedTheme() -> (isDark: Bool, isHighContrast: Bool) {
            let traits = collectionView?.traitCollection ?? UITraitCollection.current
            let isDark = (traits.userInterfaceStyle != .unspecified)
                ? (traits.userInterfaceStyle == .dark)
                : parent.palette.isDark
            let isHC = parent.palette.isHighContrast || (traits.accessibilityContrast == .high)
            return (isDark, isHC)
        }

        func applyUpdate(from next: ChapterSidebarCollectionViewRepresentable, isInitialMount: Bool) {
            let oldGroups = lastGroups
            let oldFontScale = lastFontScale
            let oldBold = lastIsBoldText
            let oldPalette = parent.palette
            let wasActiveWorkspace = parent.isActiveWorkspace

            self.parent = next
            guard let cv = collectionView, let layout else { return }

            // iPadOS 17 Keep-Alive hidden isolation (never bleeds over sibling sidebars)
            if isInitialMount || wasActiveWorkspace != next.isActiveWorkspace {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                let shouldHide = !next.isActiveWorkspace
                if cv.isHidden != shouldHide {
                    cv.isHidden = shouldHide
                }
                let targetAlpha: CGFloat = next.isActiveWorkspace ? 1.0 : 0.0
                if cv.alpha != targetAlpha {
                    cv.alpha = targetAlpha
                }
                CATransaction.commit()
            }

            let (isDark, isHC) = resolvedTheme()
            let colors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHC)
            if cv.backgroundColor != colors.sidebarBackground {
                cv.backgroundColor = colors.sidebarBackground
            }

            let groupsChanged = isInitialMount || (oldGroups != next.groups)
            let typographyChanged = (oldFontScale != next.fontScale) || (oldBold != next.isBoldText)
            let polarity = (next.palette.isDark, next.palette.isHighContrast)
            let themeChanged = (lastPalettePolarity == nil)
                || (lastPalettePolarity?.isDark != polarity.0)
                || (lastPalettePolarity?.isHighContrast != polarity.1)
                || (oldPalette != next.palette)

            if groupsChanged || typographyChanged {
                lastGroups = next.groups
                lastFontScale = next.fontScale
                lastIsBoldText = next.isBoldText
                lastPalettePolarity = polarity

                rebuildFlatItemsAndLayout(cv: cv, layout: layout)
                UIView.performWithoutAnimation {
                    cv.reloadData()
                    cv.layoutIfNeeded()
                }
                if let pendingChapterId = pendingScrollChapterId {
                    pendingScrollChapterId = nil
                    scrollChapterIntoViewIfNeeded(chapterId: pendingChapterId)
                }
                return
            }

            if themeChanged {
                lastPalettePolarity = polarity
                for cell in cv.visibleCells {
                    if let base = cell as? ChapterSidebarBaseCell {
                        base.currentIsDark = isDark
                        base.currentIsHighContrast = isHC
                        base.applyTheme(isDark: isDark, isHighContrast: isHC)
                    }
                }
            }
        }

        private func buildFlatItems(from groups: [PreparedSidebarStageGroup]) -> [ChapterSidebarFlatItem] {
            let expandedId = parent.selectionStore.currentExpandedChapterId
            var items: [ChapterSidebarFlatItem] = []
            items.reserveCapacity(40)

            for (groupIdx, group) in groups.enumerated() {
                items.append(
                    .stageHeader(
                        id: group.id,
                        stageLabel: group.stageLabel,
                        countText: group.countText,
                        isFirstGroup: groupIdx == 0
                    )
                )
                for chapter in group.chapters {
                    items.append(.chapter(chapter))
                    if expandedId == chapter.id && chapter.hasSections {
                        let count = chapter.sections.count
                        for (secIdx, section) in chapter.sections.enumerated() {
                            items.append(
                                .section(
                                    chapterId: chapter.id,
                                    section: section,
                                    isFirstInChapter: secIdx == 0,
                                    isLastInChapter: secIdx == count - 1
                                )
                            )
                        }
                    }
                }
            }
            return items
        }

        private func rebuildFlatItemsAndLayout(cv: UICollectionView, layout: ChapterSidebarCollectionLayout) {
            let store = parent.selectionStore
            flatItems = buildFlatItems(from: parent.groups)
            let config = ChapterSidebarLayoutConfig(
                viewportWidth: cv.bounds.width,
                fontScale: parent.fontScale,
                isBoldText: parent.isBoldText,
                selectedChapterId: store.currentChapterId,
                expandedChapterId: store.currentExpandedChapterId
            )
            layout.update(
                items: flatItems,
                config: config,
                isCompleted: { store.isChapterCompleted($0) },
                isBookmarked: { store.isChapterBookmarked($0) },
                activeSectionId: { store.activeSectionId(for: $0) }
            )
        }

        // MARK: - Imperative O(1) Store Change Handlers

        private func handleSelectionOrExpansionChange(
            changedChapterIds: Set<Int>,
            expansionChanged: Bool,
            animated: Bool,
            pulseChapterId: Int?
        ) {
            guard let cv = collectionView, let layout else { return }
            pendingPulseChapterId = pulseChapterId

            if !expansionChanged {
                // Only chapter selection changed without expanding/collapsing rows -> update visible cells in place!
                updateLayoutConfigOnly(cv: cv, layout: layout)
                layout.invalidateLayout()
                reconfigureVisibleChapterCells(matching: changedChapterIds, in: cv)
                pendingPulseChapterId = nil
                return
            }

            let oldItems = flatItems
            let newItems = buildFlatItems(from: parent.groups)

            // Check if this is a pure single-chapter expand or collapse (exact insert/delete animation)
            if animated && !parent.reduceMotion,
               cv.numberOfItems(inSection: 0) == oldItems.count,
               let diff = singleContiguousSectionDiff(old: oldItems, new: newItems) {
                cv.performBatchUpdates {
                    self.flatItems = newItems
                    self.updateLayoutConfigOnly(cv: cv, layout: layout)
                    if !diff.deleted.isEmpty {
                        cv.deleteItems(at: diff.deleted)
                    }
                    if !diff.inserted.isEmpty {
                        cv.insertItems(at: diff.inserted)
                    }
                }
                reconfigureVisibleChapterCells(matching: changedChapterIds, in: cv)
                pendingPulseChapterId = nil
                return
            }

            // Crisp single-frame Frame-0 swap (zero hitch on chapter switch or reduceMotion)
            flatItems = newItems
            updateLayoutConfigOnly(cv: cv, layout: layout)
            UIView.performWithoutAnimation {
                cv.reloadData()
                cv.layoutIfNeeded()
            }
            pendingPulseChapterId = nil
        }

        private func singleContiguousSectionDiff(
            old: [ChapterSidebarFlatItem],
            new: [ChapterSidebarFlatItem]
        ) -> (deleted: [IndexPath], inserted: [IndexPath])? {
            if new.count > old.count {
                // Pure insertion of sections
                var prefix = 0
                while prefix < old.count && old[prefix] == new[prefix] {
                    prefix += 1
                }
                let delta = new.count - old.count
                var suffix = 0
                while suffix < (old.count - prefix)
                    && old[old.count - 1 - suffix] == new[new.count - 1 - suffix] {
                    suffix += 1
                }
                guard prefix + suffix == old.count else { return nil }
                let inserted = (prefix..<(prefix + delta)).map { IndexPath(item: $0, section: 0) }
                return ([], inserted)
            } else if old.count > new.count {
                // Pure deletion of sections
                var prefix = 0
                while prefix < new.count && old[prefix] == new[prefix] {
                    prefix += 1
                }
                let delta = old.count - new.count
                var suffix = 0
                while suffix < (new.count - prefix)
                    && old[old.count - 1 - suffix] == new[new.count - 1 - suffix] {
                    suffix += 1
                }
                guard prefix + suffix == new.count else { return nil }
                let deleted = (prefix..<(prefix + delta)).map { IndexPath(item: $0, section: 0) }
                return (deleted, [])
            }
            return nil
        }

        private func updateLayoutConfigOnly(cv: UICollectionView, layout: ChapterSidebarCollectionLayout) {
            let store = parent.selectionStore
            let config = ChapterSidebarLayoutConfig(
                viewportWidth: cv.bounds.width,
                fontScale: parent.fontScale,
                isBoldText: parent.isBoldText,
                selectedChapterId: store.currentChapterId,
                expandedChapterId: store.currentExpandedChapterId
            )
            layout.update(
                items: flatItems,
                config: config,
                isCompleted: { store.isChapterCompleted($0) },
                isBookmarked: { store.isChapterBookmarked($0) },
                activeSectionId: { store.activeSectionId(for: $0) }
            )
        }

        private func handleStatusesChanged(_ changedChapterIds: Set<Int>) {
            guard let cv = collectionView, let layout else { return }
            updateLayoutConfigOnly(cv: cv, layout: layout)
            layout.invalidateLayout()
            reconfigureVisibleChapterCells(matching: changedChapterIds, in: cv)
        }

        private func handleActiveSectionChanged(chapterId: Int, oldSectionId: String?, newSectionId: String?) {
            guard let cv = collectionView else { return }
            let (isDark, isHC) = resolvedTheme()
            for cell in cv.visibleCells {
                guard let secCell = cell as? ChapterSidebarSectionCell,
                      secCell.currentChapterId == chapterId,
                      (secCell.currentSectionId == oldSectionId || secCell.currentSectionId == newSectionId),
                      let idxPath = cv.indexPath(for: secCell),
                      idxPath.item < flatItems.count,
                      case .section(let chId, let section, _, _) = flatItems[idxPath.item] else {
                    continue
                }
                secCell.configure(
                    chapterId: chId,
                    section: section,
                    isActive: section.id == newSectionId,
                    fontScale: parent.fontScale,
                    isBoldText: parent.isBoldText,
                    isDark: isDark,
                    isHighContrast: isHC
                )
            }
        }

        private func reconfigureVisibleChapterCells(matching chapterIds: Set<Int>, in cv: UICollectionView) {
            let (isDark, isHC) = resolvedTheme()
            let store = parent.selectionStore
            for cell in cv.visibleCells {
                guard let chCell = cell as? ChapterSidebarChapterCell,
                      chapterIds.contains(chCell.currentChapterId),
                      let idxPath = cv.indexPath(for: chCell),
                      idxPath.item < flatItems.count,
                      case .chapter(let meta) = flatItems[idxPath.item] else {
                    continue
                }
                let isSelected = (meta.id == store.currentChapterId)
                let isExpanded = isSelected && (store.currentExpandedChapterId == meta.id)
                let shouldPulse = (pendingPulseChapterId == meta.id)
                chCell.configure(
                    meta: meta,
                    isSelected: isSelected,
                    isExpanded: isExpanded,
                    isBookmarked: store.isChapterBookmarked(meta.id),
                    isCompleted: store.isChapterCompleted(meta.id),
                    fontScale: parent.fontScale,
                    isBoldText: parent.isBoldText,
                    isDark: isDark,
                    isHighContrast: isHC,
                    reduceMotion: parent.reduceMotion,
                    animateSelectionPulse: shouldPulse
                ) { [weak self] in
                    self?.parent.selectionStore.actionRouter.toggleExpand(
                        chapterId: meta.id,
                        hasSections: meta.hasSections
                    )
                }
            }
        }

        private func scrollChapterIntoViewIfNeeded(chapterId: Int) {
            guard let cv = collectionView, let layout else {
                pendingScrollChapterId = chapterId
                return
            }
            guard cv.bounds.height > 100, let frame = layout.frameForChapter(id: chapterId) else {
                pendingScrollChapterId = chapterId
                return
            }
            let topInset = cv.adjustedContentInset.top
            let bottomInset = cv.adjustedContentInset.bottom
            let viewportH = cv.bounds.height
            let visibleTop = cv.contentOffset.y + topInset + 28
            let visibleBottom = cv.contentOffset.y + viewportH - 56

            guard frame.midY < visibleTop || frame.midY > visibleBottom else { return }

            let minOffset = -topInset
            let maxOffset = max(minOffset, layout.totalContentHeight - viewportH + bottomInset)
            let targetY = min(max(frame.midY - viewportH * 0.40, minOffset), maxOffset)
            if abs(targetY - cv.contentOffset.y) > 4 {
                cv.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
            }
        }

        // MARK: - UICollectionViewDataSource

        func numberOfSections(in collectionView: UICollectionView) -> Int {
            1
        }

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            flatItems.count
        }

        func collectionView(
            _ collectionView: UICollectionView,
            cellForItemAt indexPath: IndexPath
        ) -> UICollectionViewCell {
            let item = flatItems[indexPath.item]
            let (isDark, isHC) = resolvedTheme()
            let store = parent.selectionStore

            switch item {
            case .stageHeader(_, let stageLabel, _, let isFirstGroup):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: ChapterSidebarStageHeaderCell.reuseId,
                    for: indexPath
                ) as! ChapterSidebarStageHeaderCell
                cell.configure(
                    stageLabel: stageLabel,
                    isFirstGroup: isFirstGroup,
                    fontScale: parent.fontScale,
                    isDark: isDark,
                    isHighContrast: isHC
                )
                return cell

            case .chapter(let meta):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: ChapterSidebarChapterCell.reuseId,
                    for: indexPath
                ) as! ChapterSidebarChapterCell
                let isSelected = (meta.id == store.currentChapterId)
                let isExpanded = isSelected && (store.currentExpandedChapterId == meta.id)
                let shouldPulse = (pendingPulseChapterId == meta.id)
                cell.configure(
                    meta: meta,
                    isSelected: isSelected,
                    isExpanded: isExpanded,
                    isBookmarked: store.isChapterBookmarked(meta.id),
                    isCompleted: store.isChapterCompleted(meta.id),
                    fontScale: parent.fontScale,
                    isBoldText: parent.isBoldText,
                    isDark: isDark,
                    isHighContrast: isHC,
                    reduceMotion: parent.reduceMotion,
                    animateSelectionPulse: shouldPulse
                ) { [weak self] in
                    self?.parent.selectionStore.actionRouter.toggleExpand(
                        chapterId: meta.id,
                        hasSections: meta.hasSections
                    )
                }
                return cell

            case .section(let chapterId, let section, _, _):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: ChapterSidebarSectionCell.reuseId,
                    for: indexPath
                ) as! ChapterSidebarSectionCell
                let isActive = (store.activeSectionId(for: chapterId) == section.id)
                cell.configure(
                    chapterId: chapterId,
                    section: section,
                    isActive: isActive,
                    fontScale: parent.fontScale,
                    isBoldText: parent.isBoldText,
                    isDark: isDark,
                    isHighContrast: isHC
                )
                return cell
            }
        }

        // MARK: - UICollectionViewDelegate (Instant Zero-Delay Tap + Native Context Menu)

        func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
            guard indexPath.item < flatItems.count else { return false }
            if case .stageHeader = flatItems[indexPath.item] {
                return false
            }
            return true
        }

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
            collectionView.deselectItem(at: indexPath, animated: false)
            guard indexPath.item < flatItems.count else { return }

            switch flatItems[indexPath.item] {
            case .stageHeader:
                break
            case .chapter(let meta):
                parent.selectionStore.actionRouter.selectChapter(
                    id: meta.id,
                    hasSections: meta.hasSections
                )
            case .section(let chapterId, let section, _, _):
                parent.selectionStore.actionRouter.selectSection(
                    chapterId: chapterId,
                    sectionId: section.id
                )
            }
        }

        func collectionView(
            _ collectionView: UICollectionView,
            contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
            point: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard let indexPath = indexPaths.first,
                  indexPath.item < flatItems.count,
                  case .chapter(let meta) = flatItems[indexPath.item] else {
                return nil
            }

            let store = parent.selectionStore
            let router = store.actionRouter
            let isCompleted = store.isChapterCompleted(meta.id)
            let isBookmarked = store.isChapterBookmarked(meta.id)

            return UIContextMenuConfiguration(identifier: indexPath as NSCopying, previewProvider: nil) { _ in
                let toggleCompleted = UIAction(
                    title: isCompleted ? "取消已精读标记" : "标记本章已精读",
                    image: UIImage(systemName: isCompleted ? "xmark.circle" : "checkmark.circle")
                ) { _ in
                    router.toggleCompleted(chapterId: meta.id, title: meta.title)
                }

                let toggleBookmarked = UIAction(
                    title: isBookmarked ? "取消收藏" : "收藏本章",
                    image: UIImage(systemName: isBookmarked ? "bookmark.slash" : "bookmark")
                ) { _ in
                    router.toggleBookmarked(chapterId: meta.id, numberText: meta.numberText)
                }

                let openWindowMenu = UIMenu(options: .displayInline, children: [
                    UIAction(
                        title: "在新窗口打开",
                        image: UIImage(systemName: "macwindow.badge.plus")
                    ) { _ in
                        router.openInNewWindow(chapterId: meta.id)
                    }
                ])

                return UIMenu(children: [toggleCompleted, toggleBookmarked, openWindowMenu])
            }
        }

        func collectionView(
            _ collectionView: UICollectionView,
            contextMenuConfiguration configuration: UIContextMenuConfiguration,
            highlightPreviewForItemAt indexPath: IndexPath
        ) -> UITargetedPreview? {
            guard let cell = collectionView.cellForItem(at: indexPath) as? ChapterSidebarChapterCell else {
                return nil
            }
            let params = UIPreviewParameters()
            params.backgroundColor = .clear
            params.visiblePath = UIBezierPath(
                roundedRect: cell.cardHighlightFrame,
                cornerRadius: StudioRadius.sm
            )
            return UITargetedPreview(view: cell.contentView, parameters: params)
        }
    }
}
