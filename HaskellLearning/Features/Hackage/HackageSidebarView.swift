import Observation
import SwiftUI

// MARK: - Hackage Sidebar View (120fps Keep-Alive Scope Lists + Per-Row Selection Isolation)

public struct HackageSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var selectionStore = HackageSidebarSelectionStore()
    @State private var lastHandledSidebarSyncToken: Int = 0

    // Local search & filter state (keeps keystrokes from invalidating the root store)
    @State private var searchText: String = ""
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"
    @State private var indexSignatureVisibleLimit: Int = 60
    @State private var indexPackageVisibleLimit: Int = 60

    // One-shot GPU filter-settle tokens, jump-scroll requests & incremental `+60` pagination entrance ranks
    @State private var curatedFilterSettleToken: UInt64 = 0
    @State private var indexSignatureFilterSettleToken: UInt64 = 0
    @State private var indexPackageFilterSettleToken: UInt64 = 0
    @State private var curatedJumpScrollToken: Int = 0
    @State private var curatedJumpScrollTargetId: String? = nil
    @State private var curatedResultsVersion: Int = 0
    @State private var indexSignatureJumpScrollToken: Int = 0
    @State private var indexSignatureJumpScrollTargetId: String? = nil
    @State private var indexSignatureResultsVersion: Int = 0
    @State private var indexSignaturePaginationRevealRanks: [String: Int] = [:]
    @State private var indexPackagePaginationRevealRanks: [String: Int] = [:]

    // Pre-cached default unfiltered first-60 pages populated immediately upon `isHackageIndexLoaded`
    @State private var defaultIndexSignaturesPage: [HackageIndexSignature] = []
    @State private var defaultIndexSignaturesTotal: Int = 0
    @State private var defaultIndexPackagesPage: [HackageIndexPackage] = []
    @State private var defaultIndexPackagesTotal: Int = 0

    // Per-scope cached results & filter keys (zero cross-scope clobbering or redundant async hops)
    @State private var curatedResults: [HackageSignature] = []
    @State private var curatedMatchTiersById: [String: HoogleMatchTier] = [:]
    @State private var indexSignatureResults: [HackageIndexSignature] = []
    @State private var indexSignatureMatchTiersById: [String: HoogleMatchTier] = [:]
    @State private var indexSignatureTotalCount: Int = 0
    @State private var indexPackageResults: [HackageIndexPackage] = []
    @State private var indexPackageTotalCount: Int = 0
    @State private var lastAppliedCuratedKey: String = ""
    @State private var lastAppliedIndexSignatureKey: String = ""
    @State private var lastAppliedIndexSignatureBaseKey: String = ""
    @State private var lastAppliedIndexPackageKey: String = ""
    @State private var lastAppliedIndexPackageBaseKey: String = ""
    @State private var lastDebouncedSearchText: String = ""

    @State private var cachedCuratedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部")
    ]
    @State private var cachedCorePackageOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部包")
    ]
    @State private var cachedPackageCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部分类")
    ]

    private static let pageSize = 60

    public init() {}

    private func commitScopeChange(_ newValue: HackageBrowseScope) {
        guard store.hackageScope != newValue else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.hackageScope = newValue
        }
    }

    private var searchPrompt: String {
        switch store.hackageScope {
        case .curated:
            return "搜索函数名、签名或模块"
        case .indexSignatures:
            return "搜索函数名或类型，如 (a -> b)"
        case .packages:
            return "搜索生态包名、简介或领域"
        }
    }

    private var isIndexSignatureUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedIndexPackage == "ALL"
            && selectedIndexKind == "ALL"
            && indexSignatureVisibleLimit == Self.pageSize
    }

    private var isIndexPackageUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedPackageCategory == "ALL"
            && indexPackageVisibleLimit == Self.pageSize
    }

    private func populateDefaultIndexCachesIfNeeded() {
        guard repository.isHackageIndexLoaded else { return }

        let allSigs = repository.hackageIndex.signatures
        let allPkgs = repository.hackageIndex.packages
        let needsCacheBuild = defaultIndexSignaturesPage.isEmpty
            || defaultIndexSignaturesTotal != allSigs.count
            || defaultIndexPackagesPage.isEmpty
            || defaultIndexPackagesTotal != allPkgs.count

        let sigPage = needsCacheBuild ? Array(allSigs.prefix(Self.pageSize)) : defaultIndexSignaturesPage
        let pkgPage = needsCacheBuild ? Array(allPkgs.prefix(Self.pageSize)) : defaultIndexPackagesPage

        if needsCacheBuild {
            HackageSyntaxWarmTracker.shared.prewarmIndexBatchIfNeeded(signatures: sigPage, limit: 20)
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if needsCacheBuild {
                defaultIndexSignaturesPage = sigPage
                defaultIndexSignaturesTotal = allSigs.count
                defaultIndexPackagesPage = pkgPage
                defaultIndexPackagesTotal = allPkgs.count
            }

            if indexSignatureResults.isEmpty && isIndexSignatureUnfiltered && !sigPage.isEmpty {
                indexSignatureResults = sigPage
                indexSignatureTotalCount = allSigs.count
                lastAppliedIndexSignatureKey = indexSignatureTaskKey
                lastAppliedIndexSignatureBaseKey = indexSignatureFilterBaseKey
            }

            if indexPackageResults.isEmpty && isIndexPackageUnfiltered && !pkgPage.isEmpty {
                indexPackageResults = pkgPage
                indexPackageTotalCount = allPkgs.count
                lastAppliedIndexPackageKey = indexPackageTaskKey
                lastAppliedIndexPackageBaseKey = indexPackageFilterBaseKey
            }
        }
    }

    private func rebuildFilterOptions() {
        let curatedBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .curated)
        let indexBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .indexSignatures)
        let pkgBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .packages)

        var curatedOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: curatedBookmarkCount > 0 ? curatedBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for category in repository.hackageCuratedCategories {
            curatedOpts.append(
                StudioSidebarFilterOption(id: category, title: HackageLabels.curatedCategory(category))
            )
        }

        let fromDataset = repository.hackageIndex.corePackages.map(\.name)
        let names = fromDataset.isEmpty
            ? ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
            : Array(fromDataset.prefix(12))

        var coreOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部包"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: indexBookmarkCount > 0 ? indexBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for name in names {
            coreOpts.append(StudioSidebarFilterOption(id: name, title: name))
        }
        if selectedIndexPackage != "ALL",
           selectedIndexPackage != HackageBookmarkKey.filterId,
           !coreOpts.contains(where: { $0.id == selectedIndexPackage }) {
            coreOpts.insert(
                StudioSidebarFilterOption(id: selectedIndexPackage, title: selectedIndexPackage),
                at: 2
            )
        }

        var pkgCatOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部分类"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: pkgBookmarkCount > 0 ? pkgBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for cat in (repository.hackageIndex.categories ?? []).prefix(12) {
            pkgCatOpts.append(
                StudioSidebarFilterOption(id: cat.category, title: cat.category, count: cat.count)
            )
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if cachedCuratedCategoryOptions != curatedOpts {
                cachedCuratedCategoryOptions = curatedOpts
            }
            if cachedCorePackageOptions != coreOpts {
                cachedCorePackageOptions = coreOpts
            }
            if cachedPackageCategoryOptions != pkgCatOpts {
                cachedPackageCategoryOptions = pkgCatOpts
            }
        }
    }

    private var curatedFilterBaseKey: String {
        "\(searchText)|\(selectedCuratedCategory)"
    }

    private var curatedTaskKey: String {
        let bookmarkToken = selectedCuratedCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(curatedFilterBaseKey)|\(repository.hackageSignatures.count)|\(bookmarkToken)"
    }

    private var indexSignatureFilterBaseKey: String {
        "\(searchText)|\(selectedIndexPackage)|\(selectedIndexKind)"
    }

    private var indexSignatureTaskKey: String {
        let bookmarkToken = selectedIndexPackage == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexSignatureFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexSignatureVisibleLimit)|\(bookmarkToken)"
    }

    private var indexPackageFilterBaseKey: String {
        "\(searchText)|\(selectedPackageCategory)"
    }

    private var indexPackageTaskKey: String {
        let bookmarkToken = selectedPackageCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexPackageFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexPackageVisibleLimit)|\(bookmarkToken)"
    }

    private var activeSearchTaskKey: String {
        switch store.hackageScope {
        case .curated:
            return "c::\(curatedTaskKey)"
        case .indexSignatures:
            return "i::\(indexSignatureTaskKey)"
        case .packages:
            return "p::\(indexPackageTaskKey)"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            pinnedHeader
            HairlineDivider()
            scopeListsStack
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .background(
            HackageSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultCuratedId: searchText.isEmpty ? curatedResults.first?.id : nil,
                defaultIndexSignatureId: searchText.isEmpty ? indexSignatureResults.first?.id : nil,
                defaultIndexPackageId: searchText.isEmpty ? indexPackageResults.first?.id : nil
            )
        )
        .onAppear(perform: handleOnAppear)
        .onChange(of: searchText) { _, newValue in
            if newValue != jumpCoordinator.syncedSearchText {
                jumpCoordinator.clearPinnedIndexSignature()
            }
        }
        .onChange(of: indexSignatureFilterBaseKey) { _, _ in
            if indexSignatureVisibleLimit != Self.pageSize {
                indexSignatureVisibleLimit = Self.pageSize
            }
        }
        .onChange(of: indexPackageFilterBaseKey) { _, _ in
            if indexPackageVisibleLimit != Self.pageSize {
                indexPackageVisibleLimit = Self.pageSize
            }
        }
        .onChange(of: selectedIndexPackage) { _, _ in
            rebuildFilterOptions()
        }
        .onChange(of: store.bookmarkedHackageIds) { _, _ in
            rebuildFilterOptions()
        }
        .task(id: store.hackageScope) {
            // Avoid redundant Frame-1 loading on `.curated` (CurriculumRepository background warm-up
            // already decodes `hackage_index.json` off-main-thread); await cleanly only when needed.
            guard store.hackageScope != .curated,
                  !repository.isHackageIndexLoaded,
                  !repository.isLoadingHackageIndex else { return }
            await repository.loadHackageIndexIfNeeded()
        }
        .onChange(of: repository.hackageSignatures.count) { _, _ in
            if !repository.hackageSignatures.isEmpty {
                HackageSyntaxWarmTracker.shared.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
            }
        }
        .onChange(of: repository.hackageCuratedCategories.count) { _, _ in
            rebuildFilterOptions()
        }
        .onChange(of: repository.isHackageIndexLoaded) { _, loaded in
            rebuildFilterOptions()
            if loaded {
                populateDefaultIndexCachesIfNeeded()
            }
        }
        .onChange(of: store.pendingDirectIndexSignature?.id) { _, newId in
            if newId != nil {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .onChange(of: store.hackageJumpNonce) { _, _ in
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageSearchQuery) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .onChange(of: jumpCoordinator.sidebarSyncToken) { _, _ in
            applyPendingSidebarSyncIfNeeded()
        }
        .task(id: activeSearchTaskKey) {
            await performDebouncedSearch()
        }
    }

    // MARK: - Extracted Pinned Header, Keep-Alive Scope Stack & Lifecycle

    private var pinnedHeader: some View {
        // Stationary top header pinned ABOVE keep-alive `List`s (zero `.searchable`, zero `.numericText()`, zero `matchedGeometryEffect`)
        VStack(alignment: .leading, spacing: 9) {
            HackageSidebarSearchBar(
                text: $searchText,
                prompt: searchPrompt
            )

            StudioLiquidSegmentedControl(
                options: HackageBrowseScope.allCases,
                selection: store.hackageScope,
                title: { $0.title },
                accessibilityId: { "hackage_scope_\($0.rawValue)" },
                onSelect: { nextScope in
                    commitScopeChange(nextScope)
                }
            )
            .accessibilityLabel("索引范围")

            contextualFilterStrip
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var scopeListsStack: some View {
        // Atomic single-active-scope List: zero dual-UICollectionView overlap on iPadOS 17,
        // per-slot opaque sidebar backing, and instant 0ms scope switches.
        Group {
            switch store.hackageScope {
            case .curated:
                curatedScopeList
            case .indexSignatures:
                indexSignaturesScopeList
            case .packages:
                packagesScopeList
            }
        }
        .transaction(value: store.hackageScope) { tx in
            tx.disablesAnimations = true
            tx.animation = nil
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
    }

    private var curatedScopeList: some View {
        HackageCuratedScopeList(
            results: curatedResults,
            resultsVersion: curatedResultsVersion,
            matchTiersById: curatedMatchTiersById,
            selectedCategory: selectedCuratedCategory,
            searchText: searchText,
            selectionStore: selectionStore,
            filterSettleToken: curatedFilterSettleToken,
            jumpScrollToken: curatedJumpScrollToken,
            jumpScrollTargetId: curatedJumpScrollTargetId,
            onSelect: { selectCuratedSignature($0) },
            onToggleBookmark: { id, name in
                toggleSidebarBookmark(key: HackageBookmarkKey.curated(id), displayName: name)
            },
            onResetCategory: {
                selectedCuratedCategory = "ALL"
                curatedFilterSettleToken &+= 1
            },
            onSwitchToFullIndex: { commitScopeChange(.indexSignatures) }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
    }

    private var indexSignaturesScopeList: some View {
        HackageIndexSignaturesScopeList(
            isIndexLoaded: repository.isHackageIndexLoaded,
            results: indexSignatureResults,
            resultsVersion: indexSignatureResultsVersion,
            matchTiersById: indexSignatureMatchTiersById,
            totalCount: indexSignatureTotalCount,
            selectedPackage: selectedIndexPackage,
            searchText: searchText,
            selectionStore: selectionStore,
            filterSettleToken: indexSignatureFilterSettleToken,
            jumpScrollToken: indexSignatureJumpScrollToken,
            jumpScrollTargetId: indexSignatureJumpScrollTargetId,
            paginationRevealRanks: indexSignaturePaginationRevealRanks,
            onSelect: { selectIndexSignature($0) },
            onToggleBookmark: { id, name in
                toggleSidebarBookmark(key: HackageBookmarkKey.indexSignature(id), displayName: name)
            },
            onLoadMore: {
                StudioHaptics.tap()
                indexSignatureVisibleLimit += Self.pageSize
            },
            onResetBookmarks: {
                jumpCoordinator.clearPinnedIndexSignature()
                selectedIndexPackage = "ALL"
                indexSignatureFilterSettleToken &+= 1
            },
            onResetFilters: {
                jumpCoordinator.clearPinnedIndexSignature()
                searchText = ""
                store.clearHackageSearchQuery()
                selectedIndexPackage = "ALL"
                selectedIndexKind = "ALL"
                indexSignatureFilterSettleToken &+= 1
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
    }

    private var packagesScopeList: some View {
        HackagePackagesScopeList(
            isIndexLoaded: repository.isHackageIndexLoaded,
            results: indexPackageResults,
            totalCount: indexPackageTotalCount,
            selectedCategory: selectedPackageCategory,
            searchText: searchText,
            selectionStore: selectionStore,
            filterSettleToken: indexPackageFilterSettleToken,
            paginationRevealRanks: indexPackagePaginationRevealRanks,
            onSelect: { selectIndexPackage($0) },
            onToggleBookmark: { id, name in
                toggleSidebarBookmark(key: HackageBookmarkKey.package(id), displayName: name)
            },
            onLoadMore: {
                StudioHaptics.tap()
                indexPackageVisibleLimit += Self.pageSize
            },
            onResetBookmarks: {
                selectedPackageCategory = "ALL"
                indexPackageFilterSettleToken &+= 1
            },
            onResetFilters: {
                searchText = ""
                store.clearHackageSearchQuery()
                selectedPackageCategory = "ALL"
                indexPackageFilterSettleToken &+= 1
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
    }

    private func handleOnAppear() {
        jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        applyPendingSidebarSyncIfNeeded()
        rebuildFilterOptions()
        populateDefaultIndexCachesIfNeeded()
        if curatedResults.isEmpty && !repository.hackageSignatures.isEmpty {
            refreshCuratedResults(appliedKey: curatedTaskKey, shouldAutoSync: false)
        }
        if !repository.hackageSignatures.isEmpty {
            HackageSyntaxWarmTracker.shared.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
        }
    }

    // MARK: - Contextual Filters & Kind Selector

    private var indexKindFilterMenu: some View {
        Menu {
            ForEach(["ALL", "function", "class", "data"], id: \.self) { kind in
                Button {
                    guard selectedIndexKind != kind else { return }
                    StudioHaptics.selection()
                    jumpCoordinator.clearPinnedIndexSignature()
                    selectedIndexKind = kind
                    indexSignatureFilterSettleToken &+= 1
                } label: {
                    if selectedIndexKind == kind {
                        Label(kindLabel(kind), systemImage: "checkmark")
                    } else {
                        Text(kindLabel(kind))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(kindLabel(selectedIndexKind))
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(selectedIndexKind == "ALL" ? palette.secondaryInk : palette.tintedSelectionInk)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(selectedIndexKind == "ALL" ? palette.linen : palette.tintedSelectionFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        selectedIndexKind == "ALL" ? palette.hairline : palette.tintedSelectionBorder,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: 30, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("按符号种类筛选")
        .accessibilityValue(kindLabel(selectedIndexKind))
        .animation(
            EditorialMotion.resolve(.spring(response: 0.24, dampingFraction: 0.86), reduceMotion: reduceMotion),
            value: selectedIndexKind
        )
    }

    private var contextualFilterStrip: some View {
        Group {
            switch store.hackageScope {
            case .curated:
                HackageFilterChipBar(
                    items: cachedCuratedCategoryOptions,
                    selection: selectedCuratedCategory,
                    accessibilityIdPrefix: "hackage_curated_filter_",
                    onSelect: { option in
                        guard selectedCuratedCategory != option.id else { return }
                        selectedCuratedCategory = option.id
                        curatedFilterSettleToken &+= 1
                    }
                )
            case .indexSignatures:
                HStack(spacing: 6) {
                    HackageFilterChipBar(
                        items: cachedCorePackageOptions,
                        selection: selectedIndexPackage,
                        accessibilityIdPrefix: "hackage_index_filter_",
                        onSelect: { option in
                            guard selectedIndexPackage != option.id else { return }
                            jumpCoordinator.clearPinnedIndexSignature()
                            selectedIndexPackage = option.id
                            indexSignatureFilterSettleToken &+= 1
                        }
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)

                    indexKindFilterMenu
                }
            case .packages:
                HackageFilterChipBar(
                    items: cachedPackageCategoryOptions,
                    selection: selectedPackageCategory,
                    accessibilityIdPrefix: "hackage_package_filter_",
                    onSelect: { option in
                        guard selectedPackageCategory != option.id else { return }
                        selectedPackageCategory = option.id
                        indexPackageFilterSettleToken &+= 1
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transaction(value: store.hackageScope) { tx in
            tx.disablesAnimations = true
            tx.animation = nil
        }
    }

    // MARK: - Explicit Row Selection & Quick Bookmark Toggle

    private func selectCuratedSignature(_ id: String) {
        StudioHaptics.selection()
        selectionStore.syncSelection(scope: .curated, id: id, emitPulse: true)
        guard store.selectedCuratedSignatureId != id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedCuratedSignatureId = id
        }
    }

    private func selectIndexSignature(_ item: HackageIndexSignature) {
        StudioHaptics.selection()
        if jumpCoordinator.pinnedIndexSignature?.id != item.id {
            jumpCoordinator.clearPinnedIndexSignature()
        }
        selectionStore.syncSelection(scope: .indexSignatures, id: item.id, emitPulse: true)
        guard store.selectedIndexSignature?.id != item.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedIndexSignature = item
        }
    }

    private func selectIndexPackage(_ pkg: HackageIndexPackage) {
        StudioHaptics.selection()
        selectionStore.syncSelection(scope: .packages, id: pkg.id, emitPulse: true)
        guard store.selectedIndexPackage?.id != pkg.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedIndexPackage = pkg
        }
    }

    private func toggleSidebarBookmark(key: String, displayName: String) {
        StudioHaptics.tap()
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        selectionStore.syncBookmarks(store.bookmarkedHackageIds, emitBounce: true)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已收藏 \(displayName)",
            removedMessage: "已取消收藏 \(displayName)"
        )
    }

    // MARK: - Off-Main-Thread Pre-Indexed Debounced Search (180ms Typing, <1ms Cached Default)

    private func applyPendingSidebarSyncIfNeeded() {
        guard jumpCoordinator.sidebarSyncToken != lastHandledSidebarSyncToken else { return }
        let syncToken = jumpCoordinator.sidebarSyncToken
        lastHandledSidebarSyncToken = syncToken

        let syncedQuery = jumpCoordinator.syncedSearchText
        let syncedTrimmed = syncedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let syncedIndexItems = jumpCoordinator.syncedIndexSignatureItems
        let syncedIndexTiers = jumpCoordinator.syncedIndexSignatureMatchTiers
        let syncedIndexTotal = jumpCoordinator.syncedIndexSignatureTotalCount
        let syncedIndexNeedsFullSearch = jumpCoordinator.syncedIndexSignatureNeedsFullSearch
        let syncedPkgItems = jumpCoordinator.syncedIndexPackageItems
        let syncedPkgTotal = jumpCoordinator.syncedIndexPackageTotalCount

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            searchText = syncedQuery
            selectedCuratedCategory = jumpCoordinator.syncedCuratedCategory
            selectedIndexPackage = jumpCoordinator.syncedIndexPackage
            selectedIndexKind = jumpCoordinator.syncedIndexKind
            selectedPackageCategory = jumpCoordinator.syncedPackageCategory
            indexSignatureVisibleLimit = Self.pageSize
            indexPackageVisibleLimit = Self.pageSize
            lastAppliedCuratedKey = ""
            lastAppliedIndexSignatureKey = ""
            lastAppliedIndexPackageKey = ""
            lastDebouncedSearchText = syncedTrimmed

            if let syncedIndexItems {
                indexSignatureResults = syncedIndexItems
                indexSignatureResultsVersion &+= 1
                indexSignatureMatchTiersById = syncedIndexTiers
                indexSignatureTotalCount = syncedIndexTotal ?? syncedIndexItems.count
                indexSignaturePaginationRevealRanks = [:]
                if !syncedIndexNeedsFullSearch {
                    let baseKey = "\(syncedQuery)|\(jumpCoordinator.syncedIndexPackage)|\(jumpCoordinator.syncedIndexKind)"
                    let bookmarkToken = jumpCoordinator.syncedIndexPackage == HackageBookmarkKey.filterId
                        ? store.bookmarkedHackageIds.count
                        : 0
                    lastAppliedIndexSignatureBaseKey = baseKey
                    lastAppliedIndexSignatureKey = "\(baseKey)|\(repository.isHackageIndexLoaded)|\(Self.pageSize)|\(bookmarkToken)"
                }
            }

            if let syncedPkgItems {
                indexPackageResults = syncedPkgItems
                indexPackageTotalCount = syncedPkgTotal ?? syncedPkgItems.count
                indexPackagePaginationRevealRanks = [:]
                let baseKey = "\(syncedQuery)|\(jumpCoordinator.syncedPackageCategory)"
                let bookmarkToken = jumpCoordinator.syncedPackageCategory == HackageBookmarkKey.filterId
                    ? store.bookmarkedHackageIds.count
                    : 0
                lastAppliedIndexPackageBaseKey = baseKey
                lastAppliedIndexPackageKey = "\(baseKey)|\(repository.isHackageIndexLoaded)|\(Self.pageSize)|\(bookmarkToken)"
            }

            if let curatedTargetId = jumpCoordinator.syncedCuratedTargetId {
                curatedJumpScrollTargetId = curatedTargetId
                curatedJumpScrollToken = syncToken
            }
            if let indexTargetId = jumpCoordinator.syncedIndexSignatureTargetId {
                indexSignatureJumpScrollTargetId = indexTargetId
                indexSignatureJumpScrollToken = syncToken
            }
        }
        if let syncedIndexItems, !syncedIndexItems.isEmpty {
            HackageSyntaxWarmTracker.shared.prewarmIndexBatchIfNeeded(signatures: syncedIndexItems, limit: 16)
        }
        rebuildFilterOptions()
    }

    private func performDebouncedSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searchChanged = trimmed != lastDebouncedSearchText

        switch store.hackageScope {
        case .curated:
            await performCuratedSearch(trimmed: trimmed, searchChanged: searchChanged)
        case .indexSignatures:
            await performIndexSignatureSearch(trimmed: trimmed, searchChanged: searchChanged)
        case .packages:
            await performIndexPackageSearch(trimmed: trimmed, searchChanged: searchChanged)
        }
    }

    private func performCuratedSearch(trimmed: String, searchChanged: Bool) async {
        let taskKey = curatedTaskKey
        guard taskKey != lastAppliedCuratedKey else { return }
        if searchChanged && !trimmed.isEmpty {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
        }
        refreshCuratedResults(appliedKey: taskKey, shouldAutoSync: true)
    }

    private func performIndexSignatureSearch(trimmed: String, searchChanged: Bool) async {
        let taskKey = indexSignatureTaskKey
        guard taskKey != lastAppliedIndexSignatureKey else { return }
        guard repository.isHackageIndexLoaded else { return }

        if applyUnfilteredIndexSignaturesFastPath(taskKey: taskKey) {
            return
        }

        let baseKey = indexSignatureFilterBaseKey
        let isPaginationOnly = baseKey == lastAppliedIndexSignatureBaseKey
        if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
        }

        guard let result = await fetchIndexSignaturesPage(), !Task.isCancelled else { return }

        var finalItems = result.items
        var finalTotalCount = result.totalCount
        let latestPinned = jumpCoordinator.pinnedIndexSignature
        let keepPinnedSelected = latestPinned.map { $0.id == store.selectedIndexSignature?.id } ?? false

        // If a direct-jumped signature ever falls beyond the 60-row page, pin it at index 0
        // so the sidebar row stays visible, highlighted, and 100% synchronized with the detail pane.
        if keepPinnedSelected, let pinned = latestPinned, !finalItems.contains(where: { $0.id == pinned.id }) {
            finalItems.insert(pinned, at: 0)
            finalTotalCount = max(finalTotalCount, finalItems.count)
        }

        let targetItem: HackageIndexSignature? = {
            guard !finalItems.isEmpty else { return nil }
            if keepPinnedSelected { return nil }
            let currentId = store.selectedIndexSignature?.id
            let currentStillVisible = currentId.map { id in
                finalItems.contains(where: { $0.id == id })
            } ?? false
            guard !currentStillVisible else { return nil }
            return trimmed.isEmpty
                ? finalItems.first
                : HackageJumpCoordinator.bestIndexSignatureMatch(for: trimmed, in: finalItems)
        }()

        let nextSignatureRevealRanks = Self.computePaginationRevealRanks(
            items: finalItems,
            previousCount: indexSignatureResults.count,
            isPaginationOnly: isPaginationOnly
        )

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexSignatureResults = finalItems
            indexSignatureResultsVersion &+= 1
            indexSignatureMatchTiersById = result.matchTiersById
            indexSignatureTotalCount = finalTotalCount
            indexSignaturePaginationRevealRanks = nextSignatureRevealRanks
            lastAppliedIndexSignatureKey = taskKey
            lastAppliedIndexSignatureBaseKey = baseKey
            lastDebouncedSearchText = trimmed
            if let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                store.selectedIndexSignature = targetItem
            }
        }
        if !finalItems.isEmpty {
            HackageSyntaxWarmTracker.shared.prewarmIndexBatchIfNeeded(signatures: finalItems, limit: 16)
        }
    }

    /// O(1) instant fast path: restore pre-cached default 60 rows with 0 async hops.
    private func applyUnfilteredIndexSignaturesFastPath(taskKey: String) -> Bool {
        guard isIndexSignatureUnfiltered && !defaultIndexSignaturesPage.isEmpty else { return false }

        let activePinned = jumpCoordinator.pinnedIndexSignature
        let isPinnedSelected = activePinned.map { $0.id == store.selectedIndexSignature?.id } ?? false

        var page = defaultIndexSignaturesPage
        var total = defaultIndexSignaturesTotal
        if isPinnedSelected, let pinned = activePinned, !page.contains(where: { $0.id == pinned.id }) {
            page.insert(pinned, at: 0)
            total = max(total, page.count)
        }
        let currentId = store.selectedIndexSignature?.id
        let currentStillVisible = isPinnedSelected || (currentId.map { id in
            page.contains(where: { $0.id == id })
        } ?? false)
        let targetItem = currentStillVisible ? nil : page.first

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexSignatureResults = page
            indexSignatureResultsVersion &+= 1
            indexSignatureMatchTiersById = [:]
            indexSignatureTotalCount = total
            indexSignaturePaginationRevealRanks = [:]
            lastAppliedIndexSignatureKey = taskKey
            lastAppliedIndexSignatureBaseKey = indexSignatureFilterBaseKey
            lastDebouncedSearchText = ""
            if let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                store.selectedIndexSignature = targetItem
            }
        }
        return true
    }

    private func fetchIndexSignaturesPage() async -> (
        items: [HackageIndexSignature],
        matchTiersById: [String: HoogleMatchTier],
        totalCount: Int
    )? {
        if selectedIndexPackage == HackageBookmarkKey.filterId {
            let bookmarks = store.bookmarkedHackageIds
            let limit = indexSignatureVisibleLimit
            let allHits = await repository.searchIndexSignaturesWithTiersAsync(
                query: searchText,
                package: "ALL",
                kind: selectedIndexKind,
                limit: max(repository.hackageIndex.signatures.count, 1)
            )
            guard !Task.isCancelled else { return nil }
            var matches: [HackageIndexSignature] = []
            var tiers: [String: HoogleMatchTier] = [:]
            var total = 0
            for sig in allHits.items {
                guard bookmarks.contains(HackageBookmarkKey.indexSignature(sig.id)) else { continue }
                total += 1
                if matches.count < limit {
                    matches.append(sig)
                    if let tier = allHits.matchTiersById[sig.id] {
                        tiers[sig.id] = tier
                    }
                }
            }
            return (matches, tiers, total)
        }

        return await repository.searchIndexSignaturesWithTiersAsync(
            query: searchText,
            package: selectedIndexPackage,
            kind: selectedIndexKind,
            limit: indexSignatureVisibleLimit
        )
    }

    private func performIndexPackageSearch(trimmed: String, searchChanged: Bool) async {
        let taskKey = indexPackageTaskKey
        guard taskKey != lastAppliedIndexPackageKey else { return }
        guard repository.isHackageIndexLoaded else { return }

        if applyUnfilteredIndexPackagesFastPath(taskKey: taskKey) {
            return
        }

        let baseKey = indexPackageFilterBaseKey
        let isPaginationOnly = baseKey == lastAppliedIndexPackageBaseKey
        if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
        }

        guard let result = await fetchIndexPackagesPage(trimmed: trimmed), !Task.isCancelled else { return }

        let targetPkg: HackageIndexPackage? = {
            guard !result.items.isEmpty else { return nil }
            let currentId = store.selectedIndexPackage?.id
            let currentStillVisible = currentId.map { id in
                result.items.contains(where: { $0.id == id })
            } ?? false
            guard !currentStillVisible else { return nil }
            return trimmed.isEmpty
                ? result.items.first
                : HackageJumpCoordinator.bestPackageMatch(for: trimmed, in: result.items)
        }()

        let nextPackageRevealRanks = Self.computePaginationRevealRanks(
            items: result.items,
            previousCount: indexPackageResults.count,
            isPaginationOnly: isPaginationOnly
        )

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexPackageResults = result.items
            indexPackageTotalCount = result.totalCount
            indexPackagePaginationRevealRanks = nextPackageRevealRanks
            lastAppliedIndexPackageKey = taskKey
            lastAppliedIndexPackageBaseKey = baseKey
            lastDebouncedSearchText = trimmed
            if let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                store.selectedIndexPackage = targetPkg
            }
        }
    }

    /// O(1) instant fast path: restore pre-cached default 60 packages with 0 async hops.
    private func applyUnfilteredIndexPackagesFastPath(taskKey: String) -> Bool {
        guard isIndexPackageUnfiltered && !defaultIndexPackagesPage.isEmpty else { return false }

        let page = defaultIndexPackagesPage
        let total = defaultIndexPackagesTotal
        let currentId = store.selectedIndexPackage?.id
        let currentStillVisible = currentId.map { id in
            page.contains(where: { $0.id == id })
        } ?? false
        let targetPkg = currentStillVisible ? nil : page.first

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexPackageResults = page
            indexPackageTotalCount = total
            indexPackagePaginationRevealRanks = [:]
            lastAppliedIndexPackageKey = taskKey
            lastAppliedIndexPackageBaseKey = indexPackageFilterBaseKey
            lastDebouncedSearchText = ""
            if let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                store.selectedIndexPackage = targetPkg
            }
        }
        return true
    }

    private func fetchIndexPackagesPage(trimmed: String) async -> (items: [HackageIndexPackage], totalCount: Int)? {
        if selectedPackageCategory == HackageBookmarkKey.filterId {
            let bookmarks = store.bookmarkedHackageIds
            let allPackages = repository.hackageIndex.packages
            let queryLower = trimmed.lowercased()
            let limit = indexPackageVisibleLimit
            return await Task.detached(priority: .userInitiated) {
                var matches: [HackageIndexPackage] = []
                var total = 0
                for pkg in allPackages {
                    guard bookmarks.contains(HackageBookmarkKey.package(pkg.id)) else { continue }
                    if !queryLower.isEmpty {
                        let hay = "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
                        if !hay.contains(queryLower) { continue }
                    }
                    total += 1
                    if matches.count < limit {
                        matches.append(pkg)
                    }
                }
                return (matches, total)
            }.value
        }

        return await repository.searchIndexPackagesAsync(
            query: searchText,
            category: selectedPackageCategory,
            limit: indexPackageVisibleLimit
        )
    }

    private static func computePaginationRevealRanks<T: Identifiable>(
        items: [T],
        previousCount: Int,
        isPaginationOnly: Bool
    ) -> [String: Int] where T.ID == String {
        guard isPaginationOnly, items.count > previousCount else { return [:] }
        let addedCount = min(16, items.count - previousCount)
        var ranks: [String: Int] = [:]
        ranks.reserveCapacity(addedCount)
        for offset in 0..<addedCount {
            ranks[items[previousCount + offset].id] = offset
        }
        return ranks
    }

    private func refreshCuratedResults(appliedKey: String, shouldAutoSync: Bool) {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [HackageSignature]
        let matchTiers: [String: HoogleMatchTier]
        if selectedCuratedCategory == HackageBookmarkKey.filterId {
            let baseResult = repository.searchCuratedSignaturesWithTiers(query: searchText, category: "ALL")
            filtered = baseResult.items.filter { store.isHackageBookmarked(HackageBookmarkKey.curated($0.id)) }
            matchTiers = baseResult.matchTiersById
        } else {
            let result = repository.searchCuratedSignaturesWithTiers(
                query: searchText,
                category: selectedCuratedCategory
            )
            filtered = result.items
            matchTiers = result.matchTiersById
        }

        let targetId: String? = {
            guard shouldAutoSync, !filtered.isEmpty else { return nil }
            let currentId = store.selectedCuratedSignatureId
            let currentStillVisible = currentId.map { id in
                filtered.contains(where: { $0.id == id })
            } ?? false
            guard !currentStillVisible else { return nil }
            return trimmed.isEmpty
                ? filtered.first?.id
                : HackageJumpCoordinator.bestCuratedMatch(for: trimmed, in: filtered)?.id
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            curatedResults = filtered
            curatedResultsVersion &+= 1
            curatedMatchTiersById = matchTiers
            lastAppliedCuratedKey = appliedKey
            lastDebouncedSearchText = trimmed
            if let targetId, store.selectedCuratedSignatureId != targetId {
                store.selectedCuratedSignatureId = targetId
            }
        }
    }

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "ALL": return "全种类"
        case "function": return "function"
        case "class", "typeclass": return "typeclass"
        case "data": return "data"
        default: return kind
        }
    }
}

// MARK: - Isolated Pure-GPU Scope Visibility & Pagination Entrance Modifiers

struct HackageScopeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    let scope: HackageBrowseScope
    let isDetail: Bool

    init(scope: HackageBrowseScope, isDetail: Bool) {
        self.scope = scope
        self.isDetail = isDetail
    }

    func body(content: Content) -> some View {
        let isActive = store.hackageScope == scope

        content
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .transaction(value: isActive) { tx in
                tx.disablesAnimations = true
                tx.animation = nil
            }
    }
}

/// Non-truncating pure-GPU horizontal filter chip bar for Hackage sidebars.
/// Pins `.fixedSize(horizontal: true, vertical: false)` on every chip label, count badge, and strip
/// inside a full-width horizontal `ScrollView` so `已收藏 1` and Chinese category titles never compress
/// or truncate at 316pt sidebar widths (0 `matchedGeometryEffect`, 0 `.numericText()`).
private struct HackageFilterChipBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let items: [StudioSidebarFilterOption]
    let selection: String
    let accessibilityIdPrefix: String
    let onSelect: (StudioSidebarFilterOption) -> Void

    private static var chipHeight: CGFloat { 28 }
    private static var chipSpacing: CGFloat { 6 }
    private static var chipSpring: Animation { .interactiveSpring(response: 0.28, dampingFraction: 0.82) }

    @State private var visualSelection: String
    @State private var chipSpaceId: String = "hackageChipBar_\(UUID().uuidString)"
    @State private var chipFrames: [String: CGRect] = [:]

    init(
        items: [StudioSidebarFilterOption],
        selection: String,
        accessibilityIdPrefix: String,
        onSelect: @escaping (StudioSidebarFilterOption) -> Void
    ) {
        self.items = items
        self.selection = selection
        self.accessibilityIdPrefix = accessibilityIdPrefix
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var itemIds: [String] {
        items.map(\.id)
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal) {
                ZStack(alignment: .leading) {
                    // Layer 1: Resting chip capsules behind the sliding active pill.
                    ForEach(items) { item in
                        if let frame = chipFrames[item.id], frame.width > 1 {
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )
                                .frame(width: frame.width, height: Self.chipHeight)
                                .offset(x: frame.minX)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }

                    // Layer 2: Single pure-GPU sliding accent capsule (zero matchedGeometryEffect).
                    if let activeFrame = chipFrames[visualSelection], activeFrame.width > 1 {
                        Capsule(style: .continuous)
                            .fill(palette.accent)
                            .frame(width: activeFrame.width, height: Self.chipHeight)
                            .offset(x: activeFrame.minX)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            .animation(reduceMotion ? nil : Self.chipSpring, value: visualSelection)
                    }

                    // Layer 3: Intrinsic-width foreground interactive chips (never truncated).
                    HStack(spacing: Self.chipSpacing) {
                        ForEach(items) { item in
                            chipButton(for: item, scrollProxy: scrollProxy)
                                .id(item.id)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.trailing, 24)
                }
                .padding(.vertical, 3)
                .coordinateSpace(.named(chipSpaceId))
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 22)
                }
            )
            .onAppear {
                if visualSelection != selection {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        visualSelection = selection
                    }
                }
            }
            .onChange(of: selection) { _, newSelection in
                guard visualSelection != newSelection else { return }
                if reduceMotion {
                    visualSelection = newSelection
                } else {
                    withAnimation(Self.chipSpring) {
                        visualSelection = newSelection
                    }
                }
                scrollToActiveChip(newSelection, proxy: scrollProxy)
            }
            .onChange(of: itemIds) { _, newIds in
                let valid = Set(newIds)
                let pruned = chipFrames.filter { valid.contains($0.key) }
                if pruned.count != chipFrames.count {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        chipFrames = pruned
                    }
                }
            }
        }
    }

    private func chipButton(for item: StudioSidebarFilterOption, scrollProxy: ScrollViewProxy) -> some View {
        let isSelected = visualSelection == item.id
        let hasMeasuredFrame = (chipFrames[item.id]?.width ?? 0) > 1

        return Button {
            selectChip(item, scrollProxy: scrollProxy)
        } label: {
            HStack(spacing: 4) {
                if let iconName = item.systemImage, !iconName.isEmpty {
                    Image(systemName: iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .fixedSize()
                        .accessibilityHidden(true)
                }

                ZStack {
                    Text(item.title)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .opacity(0)
                        .accessibilityHidden(true)

                    Text(item.title)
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
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)

                if let count = item.count {
                    Text("\(count)")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .opacity(isSelected ? 0.90 : 0.72)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
            .padding(.horizontal, 10.5)
            .frame(height: Self.chipHeight)
            .background {
                if !hasMeasuredFrame {
                    Capsule(style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected
                                        ? Color.clear
                                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(chipSpaceId))
            } action: { newFrame in
                updateChipFrameIfNeeded(id: item.id, newFrame: newFrame)
            }
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(item.count.map { "\(item.title)，\($0) 项" } ?? item.title)
        .accessibilityIdentifier("\(accessibilityIdPrefix)\(item.id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectChip(_ item: StudioSidebarFilterOption, scrollProxy: ScrollViewProxy) {
        if visualSelection != item.id {
            StudioHaptics.selection()
            if reduceMotion {
                visualSelection = item.id
            } else {
                withAnimation(Self.chipSpring) {
                    visualSelection = item.id
                }
            }
            scrollToActiveChip(item.id, proxy: scrollProxy)
        }

        guard selection != item.id else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(item)
        }
    }

    private func scrollToActiveChip(_ id: String, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: 0.22)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    private func updateChipFrameIfNeeded(id: String, newFrame: CGRect) {
        guard newFrame.width > 1, newFrame.minX >= -4.0, newFrame.minX < 8000.0 else { return }
        if let existing = chipFrames[id],
           abs(existing.minX - newFrame.minX) < 0.5 && abs(existing.width - newFrame.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            chipFrames[id] = newFrame
        }
    }
}

/// Smooth one-shot GPU entrance fade + 5pt rise strictly for newly appended `+60` paginated rows.
/// Uses a capped micro-stagger (<= 150ms) and settles to 0% idle CPU immediately after appearing.
private struct HackagePaginationEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let revealRank: Int?
    @State private var isRevealed: Bool

    init(revealRank: Int?) {
        self.revealRank = revealRank
        self._isRevealed = State(initialValue: revealRank == nil)
    }

    func body(content: Content) -> some View {
        let visible = isRevealed || reduceMotion || revealRank == nil

        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 5)
            .onAppear {
                guard !isRevealed else { return }
                guard !reduceMotion, let rank = revealRank else {
                    isRevealed = true
                    return
                }
                let delay = Double(min(rank, 10)) * 0.015
                withAnimation(.easeOut(duration: 0.22).delay(delay)) {
                    isRevealed = true
                }
            }
    }
}

// MARK: - Isolated Keep-Alive Scope Lists (Zero Cross-Scope & Zero Full-List Selection Invalidation)

private struct HackageCuratedScopeList: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let results: [HackageSignature]
    let resultsVersion: Int
    let matchTiersById: [String: HoogleMatchTier]
    let selectedCategory: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let jumpScrollToken: Int
    let jumpScrollTargetId: String?
    let onSelect: (String) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onResetCategory: () -> Void
    let onSwitchToFullIndex: () -> Void

    @State private var lastScrolledJumpToken: Int = 0

    private func curatedSubtitle(for sig: HackageSignature) -> String {
        if let complexity = sig.complexity, !complexity.isEmpty {
            let shortComplexity = HackageLabels.conciseComplexity(complexity)
            return "\(sig.module) · \(shortComplexity)"
        }
        return sig.module
    }

    private func scrollToJumpTargetIfPresent(proxy: ScrollViewProxy) {
        guard jumpScrollToken != 0,
              jumpScrollToken != lastScrolledJumpToken,
              let targetId = jumpScrollTargetId,
              results.contains(where: { $0.id == targetId }) else { return }
        lastScrolledJumpToken = jumpScrollToken
        if reduceMotion {
            proxy.scrollTo(targetId, anchor: .center)
        } else {
            withAnimation(.easeInOut(duration: 0.24)) {
                proxy.scrollTo(targetId, anchor: .center)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if results.isEmpty {
                    Section {
                        if selectedCategory == HackageBookmarkKey.filterId {
                            StudioSidebarEmptyState(
                                systemImage: "bookmark",
                                title: "暂无收藏",
                                resetLabel: "查看全部"
                            ) {
                                onResetCategory()
                            }
                        } else {
                            StudioSidebarEmptyState(
                                systemImage: "books.vertical",
                                title: "无匹配签名",
                                resetLabel: searchText.isEmpty ? "显示全部" : "转到全量索引"
                            ) {
                                if searchText.isEmpty {
                                    onResetCategory()
                                } else {
                                    onSwitchToFullIndex()
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(results) { sig in
                            HackageSidebarRow(
                                title: sig.name,
                                subtitle: curatedSubtitle(for: sig),
                                trailingText: nil,
                                matchTier: matchTiersById[sig.id] ?? .standard,
                                rowState: selectionStore.rowState(scope: .curated, id: sig.id),
                                paginationRevealRank: nil,
                                action: { onSelect(sig.id) },
                                onToggleBookmark: { onToggleBookmark(sig.id, sig.name) }
                            )
                            .id(sig.id)
                        }
                    }
                }
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
            .onAppear {
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: jumpScrollToken) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: resultsVersion) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
        }
    }
}

private struct HackageIndexSignaturesScopeList: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isIndexLoaded: Bool
    let results: [HackageIndexSignature]
    let resultsVersion: Int
    let matchTiersById: [String: HoogleMatchTier]
    let totalCount: Int
    let selectedPackage: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let jumpScrollToken: Int
    let jumpScrollTargetId: String?
    let paginationRevealRanks: [String: Int]
    let onSelect: (HackageIndexSignature) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    @State private var lastScrolledJumpToken: Int = 0

    private func indexSignatureSubtitle(for item: HackageIndexSignature) -> String {
        if item.typeSignature.isEmpty {
            return "\(item.packageName) · \(item.moduleName)"
        }
        return "\(item.packageName) · \(item.typeSignature)"
    }

    private func shortKindTag(_ kind: String) -> String {
        switch kind.lowercased() {
        case "function": return "fn"
        case "class", "typeclass": return "class"
        case "data": return "data"
        default: return kind
        }
    }

    private func scrollToJumpTargetIfPresent(proxy: ScrollViewProxy) {
        guard jumpScrollToken != 0,
              jumpScrollToken != lastScrolledJumpToken,
              let targetId = jumpScrollTargetId,
              results.contains(where: { $0.id == targetId }) else { return }
        lastScrolledJumpToken = jumpScrollToken
        if reduceMotion {
            proxy.scrollTo(targetId, anchor: .center)
        } else {
            withAnimation(.easeInOut(duration: 0.24)) {
                proxy.scrollTo(targetId, anchor: .center)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if !isIndexLoaded {
                    Section {
                        HackageSidebarLoadingRow(
                            message: "载入索引…",
                            palette: palette,
                            fontScale: fontScale
                        )
                    }
                } else if results.isEmpty {
                    Section {
                        if selectedPackage == HackageBookmarkKey.filterId {
                            StudioSidebarEmptyState(
                                systemImage: "bookmark",
                                title: "暂无收藏",
                                resetLabel: "查看全部"
                            ) {
                                onResetBookmarks()
                            }
                        } else {
                            StudioSidebarEmptyState(
                                systemImage: "magnifyingglass",
                                title: "无匹配签名",
                                resetLabel: "重置筛选"
                            ) {
                                onResetFilters()
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(results) { item in
                            HackageSidebarRow(
                                title: item.symbolName,
                                subtitle: indexSignatureSubtitle(for: item),
                                trailingText: shortKindTag(item.kind),
                                matchTier: matchTiersById[item.id] ?? .standard,
                                rowState: selectionStore.rowState(scope: .indexSignatures, id: item.id),
                                paginationRevealRank: paginationRevealRanks[item.id],
                                action: { onSelect(item) },
                                onToggleBookmark: { onToggleBookmark(item.id, item.symbolName) }
                            )
                            .id(item.id)
                        }

                        if results.count < totalCount {
                            HackageLoadMoreRow(
                                shownCount: results.count,
                                totalCount: totalCount,
                                action: onLoadMore
                            )
                        }
                    }
                }
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
            .onAppear {
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: jumpScrollToken) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: resultsVersion) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
        }
    }
}

private struct HackagePackagesScopeList: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isIndexLoaded: Bool
    let results: [HackageIndexPackage]
    let totalCount: Int
    let selectedCategory: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let paginationRevealRanks: [String: Int]
    let onSelect: (HackageIndexPackage) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    var body: some View {
        List {
            if !isIndexLoaded {
                Section {
                    HackageSidebarLoadingRow(
                        message: "载入生态包…",
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            } else if results.isEmpty {
                Section {
                    if selectedCategory == HackageBookmarkKey.filterId {
                        StudioSidebarEmptyState(
                            systemImage: "bookmark",
                            title: "暂无收藏",
                            resetLabel: "查看全部"
                        ) {
                            onResetBookmarks()
                        }
                    } else {
                        StudioSidebarEmptyState(
                            systemImage: "shippingbox",
                            title: "无匹配生态包",
                            resetLabel: "重置筛选"
                        ) {
                            onResetFilters()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(results) { pkg in
                        HackageSidebarRow(
                            title: pkg.name,
                            subtitle: pkg.synopsis.isEmpty ? pkg.category : pkg.synopsis,
                            trailingText: "v\(pkg.version)",
                            rowState: selectionStore.rowState(scope: .packages, id: pkg.id),
                            paginationRevealRank: paginationRevealRanks[pkg.id],
                            action: { onSelect(pkg) },
                            onToggleBookmark: { onToggleBookmark(pkg.id, pkg.name) }
                        )
                    }

                    if results.count < totalCount {
                        HackageLoadMoreRow(
                            shownCount: results.count,
                            totalCount: totalCount,
                            action: onLoadMore
                        )
                    }
                }
            }
        }
        .studioSidebarStyle()
        .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
    }
}

private struct HackageSidebarLoadingRow: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

private struct HackageLoadMoreRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let shownCount: Int
    let totalCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text("加载更多 · \(shownCount) / \(totalCount)")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 8, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("加载更多结果，当前已显示 \(shownCount) 项，共 \(totalCount) 项")
    }
}

private struct HackageSidebarRowContent: View, Equatable {
    let title: String
    let subtitle: String
    let trailingText: String?
    let matchTier: HoogleMatchTier
    let isSelected: Bool
    let isBookmarked: Bool
    let selectionPulseToken: Int
    let bookmarkBounceToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    private static func matchTagLabel(for tier: HoogleMatchTier) -> String? {
        switch tier {
        case .standard: return nil
        case .alphaEquivalent: return "α-等价"
        case .reorderedArgs: return "参数重排"
        }
    }

    var body: some View {
        let selectionSpring: Animation? = reduceMotion
            ? nil
            : .spring(response: 0.28, dampingFraction: 0.84)

        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(EditorialFonts.scaledCode(
                        14,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    ))
                    .foregroundStyle(isSelected ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .animation(selectionSpring, value: isSelected)

                Text(subtitle)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                    .lineLimit(1)
                    .animation(selectionSpring, value: isSelected)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let matchTag = Self.matchTagLabel(for: matchTier) {
                let isAlpha = matchTier == .alphaEquivalent
                Text(matchTag)
                    .font(EditorialFonts.scaled(10, weight: isAlpha ? .semibold : .medium, scale: fontScale))
                    .foregroundStyle(isAlpha ? palette.tintedSelectionInk : palette.tintedSelectionInk.opacity(0.88))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(isAlpha ? palette.tintedSelectionFill : palette.tintedSelectionFill.opacity(0.72))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isAlpha
                                    ? palette.tintedSelectionBorder
                                    : palette.tintedSelectionBorder.opacity(0.78),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .fixedSize()
            }

            if isBookmarked {
                StudioBookmarkGlyph(
                    isBookmarked: true,
                    size: 10,
                    reduceMotion: reduceMotion,
                    bounceTrigger: bookmarkBounceToken
                )
                .transition(.scale(scale: 0.35).combined(with: .opacity))
            }

            if let trailingText, !trailingText.isEmpty {
                Text(trailingText)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                    .fixedSize()
                    .animation(selectionSpring, value: isSelected)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.56),
            value: isBookmarked
        )
        .padding(.leading, 16)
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
                .opacity(isSelected ? 1 : 0)
                .animation(selectionSpring, value: isSelected)
        )
        .overlay(alignment: .leading) {
            // Always mounted for invariant cell topology; pure-GPU vertical rail bloom + one-shot concentric pulse
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion
                )

                StudioSidebarSelectionRail(
                    isSelected: isSelected,
                    reduceMotion: reduceMotion
                )
            }
            .frame(width: 2.5, height: 18)
            .padding(.leading, 4)
            .accessibilityHidden(true)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct HackageSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let trailingText: String?
    var matchTier: HoogleMatchTier = .standard
    let rowState: HackageSidebarRowState
    let paginationRevealRank: Int?
    let action: () -> Void
    let onToggleBookmark: () -> Void

    var body: some View {
        let isSelected = rowState.isSelected
        let isBookmarked = rowState.isBookmarked

        Button(action: action) {
            HackageSidebarRowContent(
                title: title,
                subtitle: subtitle,
                trailingText: trailingText,
                matchTier: matchTier,
                isSelected: isSelected,
                isBookmarked: isBookmarked,
                selectionPulseToken: rowState.selectionPulseToken,
                bookmarkBounceToken: rowState.bookmarkBounceToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .modifier(HackagePaginationEntranceModifier(revealRank: paginationRevealRank))
        .contextMenu {
            Button(action: onToggleBookmark) {
                Label(
                    isBookmarked ? "取消收藏" : "收藏",
                    systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
                )
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Isolated Active-Mode Leaves (Zero Hackage Body Re-Evaluation on Tab Switch)

private struct HackageSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "hackage_sidebar_search",
            isActiveWorkspace: store.activeMode == .hackage
        )
    }
}

struct HackageWebToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.openURL) private var openURL

    init() {}

    private var webURL: URL? {
        switch store.hackageScope {
        case .curated:
            let sig: HackageSignature? = {
                if let id = store.selectedCuratedSignatureId,
                   let direct = repository.hackageSignature(id: id) {
                    return direct
                }
                return repository.hackageSignatures.first
            }()
            return sig.flatMap { URL(string: $0.hackageUrl) }
        case .indexSignatures:
            let item = store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
            return item.flatMap { URL(string: $0.hackageUrl) }
        case .packages:
            let pkg = store.selectedIndexPackage ?? repository.hackageIndex.packages.first
            return pkg.flatMap { URL(string: $0.hackageUrl) }
        }
    }

    var body: some ToolbarContent {
        if store.activeMode == .hackage, let url = webURL {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    openURL(url)
                } label: {
                    Label("Hackage 文档", systemImage: "safari")
                }
                .accessibilityLabel("在浏览器中打开 Hackage 文档")
            }
        }
    }
}
