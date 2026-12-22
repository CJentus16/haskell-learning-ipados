import Observation
import SwiftUI

// MARK: - Namespaced Hackage Bookmark Keys & Cross-Column Jump Coordinator

private enum HackageBookmarkKey {
    static let filterId = "__BOOKMARKED__"

    static func curated(_ id: String) -> String { "curated::\(id)" }
    static func indexSignature(_ id: String) -> String { "index::\(id)" }
    static func package(_ id: String) -> String { "pkg::\(id)" }

    static func count(in bookmarks: Set<String>, for scope: HackageBrowseScope) -> Int {
        let prefix: String
        switch scope {
        case .curated: prefix = "curated::"
        case .indexSignatures: prefix = "index::"
        case .packages: prefix = "pkg::"
        }
        var total = 0
        for key in bookmarks where key.hasPrefix(prefix) {
            total += 1
        }
        return total
    }
}

/// Shared `@MainActor` coordinator unifying incoming Hackage cross-links and Detail actions
/// across BOTH Regular Split View (Sidebar + Detail mounted) and Compact width (Detail-only
/// Slide Over / 1/3 Split View where `HackageSidebarView` is not mounted).
@MainActor
@Observable
private final class HackageJumpCoordinator {
    static let shared = HackageJumpCoordinator()

    @ObservationIgnored private var lastConsumedNonce: Int = 0
    @ObservationIgnored private var activeTask: Task<Void, Never>?

    var sidebarSyncToken: Int = 0
    var syncedSearchText: String = ""
    var syncedCuratedCategory: String = "ALL"
    var syncedIndexPackage: String = "ALL"
    var syncedIndexKind: String = "ALL"
    var syncedPackageCategory: String = "ALL"

    private init() {}

    static func bestCuratedMatch(for query: String, in items: [HackageSignature]) -> HackageSignature? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exact = items.first(where: { $0.id.lowercased() == q || $0.name.lowercased() == q }) {
            return exact
        }
        if let prefixed = items.first(where: { $0.name.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    static func bestIndexSignatureMatch(for query: String, in items: [HackageIndexSignature]) -> HackageIndexSignature? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exactBase = items.first(where: { $0.symbolName.lowercased() == q && $0.packageName == "base" }) {
            return exactBase
        }
        if let exact = items.first(where: { $0.symbolName.lowercased() == q }) {
            return exact
        }
        if let prefixedBase = items.first(where: { $0.symbolName.lowercased().hasPrefix(q) && $0.packageName == "base" }) {
            return prefixedBase
        }
        if let prefixed = items.first(where: { $0.symbolName.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    static func bestPackageMatch(for query: String, in items: [HackageIndexPackage]) -> HackageIndexPackage? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exact = items.first(where: { $0.name.lowercased() == q }) {
            return exact
        }
        if let prefixed = items.first(where: { $0.name.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    private func publishSidebarSync(
        searchText: String,
        curatedCategory: String = "ALL",
        indexPackage: String = "ALL",
        indexKind: String = "ALL",
        packageCategory: String = "ALL"
    ) {
        syncedSearchText = searchText
        syncedCuratedCategory = curatedCategory
        syncedIndexPackage = indexPackage
        syncedIndexKind = indexKind
        syncedPackageCategory = packageCategory
        sidebarSyncToken &+= 1
    }

    func consumeIfNeeded(store: AppStateStore, repository: CurriculumRepository) {
        let incoming = store.hackageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonceChanged = store.hackageJumpNonce != lastConsumedNonce
        guard nonceChanged || !incoming.isEmpty else { return }

        lastConsumedNonce = store.hackageJumpNonce
        let requestedScope = store.hackageScope
        store.clearHackageSearchQuery()

        activeTask?.cancel()

        // Direct curated ID jump (e.g. `store.jumpToHackageCurated(id:)` from Reader):
        // clear any stale sidebar filter so the selected signature is visible and highlighted.
        if incoming.isEmpty {
            if requestedScope == .curated {
                publishSidebarSync(searchText: "")
            }
            return
        }

        // Special package filter prefix `pkg:<name>` from Detail views
        if incoming.hasPrefix("pkg:") {
            let pkgName = String(incoming.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pkgName.isEmpty else { return }
            activeTask = Task { @MainActor [weak self] in
                guard let self else { return }
                if !repository.isHackageIndexLoaded {
                    await repository.loadHackageIndexIfNeeded()
                }
                guard !Task.isCancelled else { return }

                let pkgResult = await repository.searchIndexSignaturesAsync(
                    query: "",
                    package: pkgName,
                    kind: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }

                if let first = pkgResult.items.first {
                    store.hackageScope = .indexSignatures
                    store.selectedIndexSignature = first
                    publishSidebarSync(searchText: "", indexPackage: pkgName)
                    return
                }

                // Non-core package: fall back to searching the package name across all indexed signatures
                let fallback = await repository.searchIndexSignaturesAsync(
                    query: pkgName,
                    package: "ALL",
                    kind: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }
                store.hackageScope = .indexSignatures
                if let best = Self.bestIndexSignatureMatch(for: pkgName, in: fallback.items) {
                    store.selectedIndexSignature = best
                }
                if !fallback.items.isEmpty {
                    publishSidebarSync(searchText: pkgName)
                } else {
                    publishSidebarSync(searchText: "", indexPackage: pkgName)
                }
            }
            return
        }

        // Synchronous fast path when `.curated` matches immediately
        if requestedScope == .curated {
            let curatedHits = repository.searchCuratedSignatures(query: incoming, category: "ALL")
            if let bestCurated = Self.bestCuratedMatch(for: incoming, in: curatedHits) {
                store.hackageScope = .curated
                store.selectedCuratedSignatureId = bestCurated.id
                publishSidebarSync(searchText: incoming)
                return
            }
        }

        // Async resolution for `.indexSignatures`, `.packages`, or `.curated` misses (e.g. `Profunctor`)
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            if requestedScope == .curated && repository.hackageSignatures.isEmpty {
                await repository.ensureCoreSecondaryLoaded()
                guard !Task.isCancelled else { return }
                let lateCuratedHits = repository.searchCuratedSignatures(query: incoming, category: "ALL")
                if let bestCurated = Self.bestCuratedMatch(for: incoming, in: lateCuratedHits) {
                    store.hackageScope = .curated
                    store.selectedCuratedSignatureId = bestCurated.id
                    publishSidebarSync(searchText: incoming)
                    return
                }
            }

            if !repository.isHackageIndexLoaded {
                await repository.loadHackageIndexIfNeeded()
            }
            guard !Task.isCancelled else { return }

            if requestedScope == .packages {
                let pkgResult = await repository.searchIndexPackagesAsync(
                    query: incoming,
                    category: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }
                store.hackageScope = .packages
                if let best = Self.bestPackageMatch(for: incoming, in: pkgResult.items) {
                    store.selectedIndexPackage = best
                }
                publishSidebarSync(searchText: incoming)
                return
            }

            // Try full Hoogle signature index first
            let idxResult = await repository.searchIndexSignaturesAsync(
                query: incoming,
                package: "ALL",
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let bestSig = Self.bestIndexSignatureMatch(for: incoming, in: idxResult.items) {
                store.hackageScope = .indexSignatures
                store.selectedIndexSignature = bestSig
                publishSidebarSync(searchText: incoming)
                return
            }

            // Automatic fallback to `.packages` when `.indexSignatures` has 0 hits (e.g. `Profunctor` -> `profunctors`)
            let pkgFallback = await repository.searchIndexPackagesAsync(
                query: incoming,
                category: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let bestPkg = Self.bestPackageMatch(for: incoming, in: pkgFallback.items) {
                store.hackageScope = .packages
                store.selectedIndexPackage = bestPkg
                publishSidebarSync(searchText: incoming)
                return
            }

            // No matches in any scope: land cleanly on `.indexSignatures` with query visible
            store.hackageScope = .indexSignatures
            publishSidebarSync(searchText: incoming)
        }
    }
}

// MARK: - Hackage Sidebar View (120fps Keep-Alive Scope Lists + Instant Default Cache)

public struct HackageSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var lastHandledSidebarSyncToken: Int = 0
    @State private var mountedSidebarScopes: Set<HackageBrowseScope> = [.curated]

    // Local search & filter state (keeps keystrokes from invalidating the root store)
    @State private var searchText: String = ""
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"
    @State private var indexSignatureVisibleLimit: Int = 60
    @State private var indexPackageVisibleLimit: Int = 60

    // Pre-cached default unfiltered first-60 pages populated immediately upon `isHackageIndexLoaded`
    @State private var defaultIndexSignaturesPage: [HackageIndexSignature] = []
    @State private var defaultIndexSignaturesTotal: Int = 0
    @State private var defaultIndexPackagesPage: [HackageIndexPackage] = []
    @State private var defaultIndexPackagesTotal: Int = 0

    // Per-scope cached results & filter keys (zero cross-scope clobbering or redundant async hops)
    @State private var curatedResults: [HackageSignature] = []
    @State private var indexSignatureResults: [HackageIndexSignature] = []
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
        if !mountedSidebarScopes.contains(newValue) {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                _ = mountedSidebarScopes.insert(newValue)
            }
        }
        store.hackageScope = newValue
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

    private var sidebarSubtitle: String {
        switch store.hackageScope {
        case .curated:
            return "精选核心签名 · \(curatedResults.count) / \(repository.hackageSignatures.count)"
        case .indexSignatures:
            if !repository.isHackageIndexLoaded {
                return "正在载入 13,000+ 全量签名…"
            }
            return "全量 Hoogle 索引 · \(indexSignatureTotalCount) 项"
        case .packages:
            if !repository.isHackageIndexLoaded {
                return "正在载入 Hackage 生态包…"
            }
            return "热门生态包 · \(indexPackageTotalCount) 包"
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
            HackageSyntaxWarmTracker.prewarmIndexSignatureIfNeeded(sigPage.first)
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

            // Pre-mount both background scope lists immediately once default 60 rows are cached
            // so switching 精选 ↔ 全量 ↔ 生态包 is a pure-GPU <1ms cross-fade with 0 UITableView creation!
            mountedSidebarScopes.insert(.indexSignatures)
            mountedSidebarScopes.insert(.packages)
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

                HStack(alignment: .center, spacing: 8) {
                    Text(sidebarSubtitle)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    headerAccessory
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            HairlineDivider()

            // Keep-alive 3-scope Lists: zero UITableView teardown/rebuild stutter, <1ms 0.15s pure-GPU cross-fade
            ZStack {
                if mountedSidebarScopes.contains(.curated) || store.hackageScope == .curated {
                    HackageCuratedScopeList(
                        results: curatedResults,
                        selectedCategory: selectedCuratedCategory,
                        searchText: searchText,
                        onSelect: { selectCuratedSignature($0) },
                        onResetCategory: { selectedCuratedCategory = "ALL" },
                        onSwitchToFullIndex: { commitScopeChange(.indexSignatures) }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .curated, isDetail: false))
                }

                if mountedSidebarScopes.contains(.indexSignatures) || store.hackageScope == .indexSignatures {
                    HackageIndexSignaturesScopeList(
                        isIndexLoaded: repository.isHackageIndexLoaded,
                        results: indexSignatureResults,
                        totalCount: indexSignatureTotalCount,
                        selectedPackage: selectedIndexPackage,
                        searchText: searchText,
                        onSelect: { selectIndexSignature($0) },
                        onLoadMore: {
                            StudioHaptics.selection()
                            indexSignatureVisibleLimit += Self.pageSize
                        },
                        onResetBookmarks: { selectedIndexPackage = "ALL" },
                        onResetFilters: {
                            searchText = ""
                            store.clearHackageSearchQuery()
                            selectedIndexPackage = "ALL"
                            selectedIndexKind = "ALL"
                        }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .indexSignatures, isDetail: false))
                }

                if mountedSidebarScopes.contains(.packages) || store.hackageScope == .packages {
                    HackagePackagesScopeList(
                        isIndexLoaded: repository.isHackageIndexLoaded,
                        results: indexPackageResults,
                        totalCount: indexPackageTotalCount,
                        selectedCategory: selectedPackageCategory,
                        searchText: searchText,
                        onSelect: { selectIndexPackage($0) },
                        onLoadMore: {
                            StudioHaptics.selection()
                            indexPackageVisibleLimit += Self.pageSize
                        },
                        onResetBookmarks: { selectedPackageCategory = "ALL" },
                        onResetFilters: {
                            searchText = ""
                            store.clearHackageSearchQuery()
                            selectedPackageCategory = "ALL"
                        }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .packages, isDetail: false))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            if !mountedSidebarScopes.contains(store.hackageScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedSidebarScopes.insert(store.hackageScope)
                }
            }
            rebuildFilterOptions()
            populateDefaultIndexCachesIfNeeded()
            if curatedResults.isEmpty && !repository.hackageSignatures.isEmpty {
                refreshCuratedResults(appliedKey: curatedTaskKey, shouldAutoSync: false)
            }
            if !repository.hackageSignatures.isEmpty {
                HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
            }
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            applyPendingSidebarSyncIfNeeded()
        }
        .onChange(of: store.hackageScope) { _, newValue in
            if !mountedSidebarScopes.contains(newValue) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedSidebarScopes.insert(newValue)
                }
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
                HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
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

    // MARK: - Header Accessory & Contextual Filters

    @ViewBuilder
    private var headerAccessory: some View {
        if repository.isLoadingHackageIndex {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
        } else if store.hackageScope == .indexSignatures {
            Menu {
                ForEach(["ALL", "function", "typeclass", "data"], id: \.self) { kind in
                    Button {
                        StudioHaptics.selection()
                        selectedIndexKind = kind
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
                .foregroundStyle(selectedIndexKind == "ALL" ? palette.secondaryInk : palette.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(selectedIndexKind == "ALL" ? palette.linen : palette.accentTint)
                )
                .frame(minHeight: 30, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("按符号种类筛选")
            .accessibilityValue(kindLabel(selectedIndexKind))
        }
    }

    private var contextualFilterStrip: some View {
        ZStack {
            StudioLiquidFilterChipBar(
                items: cachedCuratedCategoryOptions,
                selection: selectedCuratedCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_curated_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedCuratedCategory != option.id else { return }
                    selectedCuratedCategory = option.id
                }
            )
            .opacity(store.hackageScope == .curated ? 1 : 0)
            .allowsHitTesting(store.hackageScope == .curated)
            .accessibilityHidden(store.hackageScope != .curated)
            .zIndex(store.hackageScope == .curated ? 1 : 0)

            StudioLiquidFilterChipBar(
                items: cachedCorePackageOptions,
                selection: selectedIndexPackage,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_index_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedIndexPackage != option.id else { return }
                    selectedIndexPackage = option.id
                }
            )
            .opacity(store.hackageScope == .indexSignatures ? 1 : 0)
            .allowsHitTesting(store.hackageScope == .indexSignatures)
            .accessibilityHidden(store.hackageScope != .indexSignatures)
            .zIndex(store.hackageScope == .indexSignatures ? 1 : 0)

            StudioLiquidFilterChipBar(
                items: cachedPackageCategoryOptions,
                selection: selectedPackageCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_package_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedPackageCategory != option.id else { return }
                    selectedPackageCategory = option.id
                }
            )
            .opacity(store.hackageScope == .packages ? 1 : 0)
            .allowsHitTesting(store.hackageScope == .packages)
            .accessibilityHidden(store.hackageScope != .packages)
            .zIndex(store.hackageScope == .packages ? 1 : 0)
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .easeOut(duration: 0.15)
            }
        }
    }

    // MARK: - Explicit Row Selection

    private func selectCuratedSignature(_ id: String) {
        guard store.selectedCuratedSignatureId != id else { return }
        StudioHaptics.selection()
        store.selectedCuratedSignatureId = id
    }

    private func selectIndexSignature(_ item: HackageIndexSignature) {
        guard store.selectedIndexSignature?.id != item.id else { return }
        StudioHaptics.selection()
        store.selectedIndexSignature = item
    }

    private func selectIndexPackage(_ pkg: HackageIndexPackage) {
        guard store.selectedIndexPackage?.id != pkg.id else { return }
        StudioHaptics.selection()
        store.selectedIndexPackage = pkg
    }

    // MARK: - Off-Main-Thread Pre-Indexed Debounced Search (180ms Typing, <1ms Cached Default)

    private func applyPendingSidebarSyncIfNeeded() {
        guard jumpCoordinator.sidebarSyncToken != lastHandledSidebarSyncToken else { return }
        lastHandledSidebarSyncToken = jumpCoordinator.sidebarSyncToken

        let syncedTrimmed = jumpCoordinator.syncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            searchText = jumpCoordinator.syncedSearchText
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
        }
        rebuildFilterOptions()
    }

    private func performDebouncedSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searchChanged = trimmed != lastDebouncedSearchText

        switch store.hackageScope {
        case .curated:
            let taskKey = curatedTaskKey
            guard taskKey != lastAppliedCuratedKey else { return }
            if searchChanged && !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }
            refreshCuratedResults(appliedKey: taskKey, shouldAutoSync: true)

        case .indexSignatures:
            let taskKey = indexSignatureTaskKey
            guard taskKey != lastAppliedIndexSignatureKey else { return }
            guard repository.isHackageIndexLoaded else { return }

            // O(1) instant fast path: restore pre-cached default 60 rows with 0 async hops
            if isIndexSignatureUnfiltered && !defaultIndexSignaturesPage.isEmpty {
                let page = defaultIndexSignaturesPage
                let total = defaultIndexSignaturesTotal
                let currentId = store.selectedIndexSignature?.id
                let currentStillVisible = currentId.map { id in
                    page.contains(where: { $0.id == id })
                } ?? false
                let targetItem = currentStillVisible ? nil : page.first

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    indexSignatureResults = page
                    indexSignatureTotalCount = total
                    lastAppliedIndexSignatureKey = taskKey
                    lastAppliedIndexSignatureBaseKey = indexSignatureFilterBaseKey
                    lastDebouncedSearchText = ""
                }
                if let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                    store.selectedIndexSignature = targetItem
                }
                return
            }

            let baseKey = indexSignatureFilterBaseKey
            let isPaginationOnly = baseKey == lastAppliedIndexSignatureBaseKey
            if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            let result: (items: [HackageIndexSignature], totalCount: Int)
            if selectedIndexPackage == HackageBookmarkKey.filterId {
                let bookmarks = store.bookmarkedHackageIds
                let allSignatures = repository.hackageIndex.signatures
                let queryLower = trimmed.lowercased()
                let kindFilter = selectedIndexKind == "ALL" ? nil : selectedIndexKind.lowercased()
                let limit = indexSignatureVisibleLimit
                result = await Task.detached(priority: .userInitiated) {
                    var matches: [HackageIndexSignature] = []
                    var total = 0
                    for sig in allSignatures {
                        guard bookmarks.contains(HackageBookmarkKey.indexSignature(sig.id)) else { continue }
                        if let kindFilter, sig.kind.lowercased() != kindFilter { continue }
                        if !queryLower.isEmpty {
                            let hay = "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName)".lowercased()
                            if !hay.contains(queryLower) { continue }
                        }
                        total += 1
                        if matches.count < limit {
                            matches.append(sig)
                        }
                    }
                    return (matches, total)
                }.value
            } else {
                result = await repository.searchIndexSignaturesAsync(
                    query: searchText,
                    package: selectedIndexPackage,
                    kind: selectedIndexKind,
                    limit: indexSignatureVisibleLimit
                )
            }
            guard !Task.isCancelled else { return }

            let targetItem: HackageIndexSignature? = {
                guard !result.items.isEmpty else { return nil }
                let currentId = store.selectedIndexSignature?.id
                let currentStillVisible = currentId.map { id in
                    result.items.contains(where: { $0.id == id })
                } ?? false
                guard !currentStillVisible else { return nil }
                return trimmed.isEmpty
                    ? result.items.first
                    : HackageJumpCoordinator.bestIndexSignatureMatch(for: trimmed, in: result.items)
            }()

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                indexSignatureResults = result.items
                indexSignatureTotalCount = result.totalCount
                lastAppliedIndexSignatureKey = taskKey
                lastAppliedIndexSignatureBaseKey = baseKey
                lastDebouncedSearchText = trimmed
            }
            if let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                store.selectedIndexSignature = targetItem
            }

        case .packages:
            let taskKey = indexPackageTaskKey
            guard taskKey != lastAppliedIndexPackageKey else { return }
            guard repository.isHackageIndexLoaded else { return }

            // O(1) instant fast path: restore pre-cached default 60 packages with 0 async hops
            if isIndexPackageUnfiltered && !defaultIndexPackagesPage.isEmpty {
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
                    lastAppliedIndexPackageKey = taskKey
                    lastAppliedIndexPackageBaseKey = indexPackageFilterBaseKey
                    lastDebouncedSearchText = ""
                }
                if let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                    store.selectedIndexPackage = targetPkg
                }
                return
            }

            let baseKey = indexPackageFilterBaseKey
            let isPaginationOnly = baseKey == lastAppliedIndexPackageBaseKey
            if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            let result: (items: [HackageIndexPackage], totalCount: Int)
            if selectedPackageCategory == HackageBookmarkKey.filterId {
                let bookmarks = store.bookmarkedHackageIds
                let allPackages = repository.hackageIndex.packages
                let queryLower = trimmed.lowercased()
                let limit = indexPackageVisibleLimit
                result = await Task.detached(priority: .userInitiated) {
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
            } else {
                result = await repository.searchIndexPackagesAsync(
                    query: searchText,
                    category: selectedPackageCategory,
                    limit: indexPackageVisibleLimit
                )
            }
            guard !Task.isCancelled else { return }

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

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                indexPackageResults = result.items
                indexPackageTotalCount = result.totalCount
                lastAppliedIndexPackageKey = taskKey
                lastAppliedIndexPackageBaseKey = baseKey
                lastDebouncedSearchText = trimmed
            }
            if let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                store.selectedIndexPackage = targetPkg
            }
        }
    }

    private func refreshCuratedResults(appliedKey: String, shouldAutoSync: Bool) {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [HackageSignature]
        if selectedCuratedCategory == HackageBookmarkKey.filterId {
            let baseMatches = repository.searchCuratedSignatures(query: searchText, category: "ALL")
            filtered = baseMatches.filter { store.isHackageBookmarked(HackageBookmarkKey.curated($0.id)) }
        } else {
            filtered = repository.searchCuratedSignatures(
                query: searchText,
                category: selectedCuratedCategory
            )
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
            lastAppliedCuratedKey = appliedKey
            lastDebouncedSearchText = trimmed
        }
        if let targetId, store.selectedCuratedSignatureId != targetId {
            store.selectedCuratedSignatureId = targetId
        }
    }

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "ALL": return "全种类"
        case "function": return "function"
        case "typeclass": return "typeclass"
        case "data": return "data"
        default: return kind
        }
    }
}

// MARK: - Isolated Pure-GPU Scope Visibility Modifier (Sidebar 0.15s / Detail 0.16s + Subtle Scale)

private struct HackageScopeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let scope: HackageBrowseScope
    let isDetail: Bool

    func body(content: Content) -> some View {
        let isActive = store.hackageScope == scope
        let duration: Double = isDetail ? 0.16 : 0.15

        content
            .opacity(isActive ? 1 : 0)
            .scaleEffect(isDetail && !reduceMotion ? (isActive ? 1.0 : 0.992) : 1.0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .transaction(value: isActive) { tx in
                if reduceMotion {
                    tx.animation = nil
                } else {
                    tx.disablesAnimations = false
                    tx.animation = .easeOut(duration: duration)
                }
            }
    }
}

// MARK: - Isolated Keep-Alive Scope Lists (Zero Cross-Scope Selection Invalidation)

private struct HackageCuratedScopeList: View {
    @Environment(AppStateStore.self) private var store

    let results: [HackageSignature]
    let selectedCategory: String
    let searchText: String
    let onSelect: (String) -> Void
    let onResetCategory: () -> Void
    let onSwitchToFullIndex: () -> Void

    private var activeCuratedId: String? {
        store.selectedCuratedSignatureId ?? (searchText.isEmpty ? results.first?.id : nil)
    }

    private func curatedSubtitle(for sig: HackageSignature) -> String {
        if let complexity = sig.complexity, !complexity.isEmpty {
            let shortComplexity = HackageLabels.conciseComplexity(complexity)
            return "\(sig.module) · \(shortComplexity)"
        }
        return sig.module
    }

    var body: some View {
        List {
            if results.isEmpty {
                Section {
                    if selectedCategory == HackageBookmarkKey.filterId {
                        StudioSidebarEmptyState(
                            systemImage: "bookmark",
                            title: "暂无收藏签名",
                            message: "在右侧详情页点击书签图标，即可固定常用核心签名。",
                            resetLabel: "查看全部"
                        ) {
                            onResetCategory()
                        }
                    } else {
                        StudioSidebarEmptyState(
                            systemImage: "books.vertical",
                            title: "未找到精选签名",
                            message: "可切换到「全量」索引检索 13,000+ 条签名，或清除筛选词。",
                            resetLabel: searchText.isEmpty ? "显示全部分类" : "转到全量索引"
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
                        let isSelected = activeCuratedId == sig.id
                        let isBookmarked = store.isHackageBookmarked(HackageBookmarkKey.curated(sig.id))
                        HackageSidebarRow(
                            title: sig.name,
                            subtitle: curatedSubtitle(for: sig),
                            trailingText: (sig.laws?.count ?? 0) > 0 ? "\(sig.laws?.count ?? 0) 定律" : nil,
                            isSelected: isSelected,
                            isBookmarked: isBookmarked,
                            action: { onSelect(sig.id) }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        selectedCategory == "ALL"
                            ? "精选核心签名"
                            : (selectedCategory == HackageBookmarkKey.filterId
                                ? "已收藏精选签名"
                                : HackageLabels.curatedCategory(selectedCategory)),
                        countText: "\(results.count)"
                    )
                }
            }
        }
        .studioSidebarStyle()
    }
}

private struct HackageIndexSignaturesScopeList: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let isIndexLoaded: Bool
    let results: [HackageIndexSignature]
    let totalCount: Int
    let selectedPackage: String
    let searchText: String
    let onSelect: (HackageIndexSignature) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    private var activeIndexSignatureId: String? {
        store.selectedIndexSignature?.id ?? (searchText.isEmpty ? results.first?.id : nil)
    }

    private func indexSignatureSubtitle(for item: HackageIndexSignature) -> String {
        if item.typeSignature.isEmpty {
            return "\(item.packageName) · \(item.moduleName)"
        }
        return "\(item.packageName) · \(item.typeSignature)"
    }

    private func shortKindTag(_ kind: String) -> String {
        switch kind.lowercased() {
        case "function": return "fn"
        case "typeclass": return "class"
        case "data": return "data"
        default: return kind
        }
    }

    var body: some View {
        List {
            if !isIndexLoaded {
                Section {
                    HackageSidebarLoadingRow(
                        message: "正在后台解码 Hackage 全量签名索引…",
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            } else if results.isEmpty {
                Section {
                    if selectedPackage == HackageBookmarkKey.filterId {
                        StudioSidebarEmptyState(
                            systemImage: "bookmark",
                            title: "暂无收藏索引签名",
                            message: "在右侧详情页点击书签图标，即可收藏任意全量索引签名。",
                            resetLabel: "查看全部"
                        ) {
                            onResetBookmarks()
                        }
                    } else {
                        StudioSidebarEmptyState(
                            systemImage: "magnifyingglass",
                            title: "未匹配到类型签名",
                            message: "尝试缩短关键词或重置包与种类筛选。",
                            resetLabel: "重置筛选"
                        ) {
                            onResetFilters()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(results) { item in
                        let isSelected = activeIndexSignatureId == item.id
                        let isBookmarked = store.isHackageBookmarked(HackageBookmarkKey.indexSignature(item.id))
                        HackageSidebarRow(
                            title: item.symbolName,
                            subtitle: indexSignatureSubtitle(for: item),
                            trailingText: shortKindTag(item.kind),
                            isSelected: isSelected,
                            isBookmarked: isBookmarked,
                            action: { onSelect(item) }
                        )
                    }

                    if results.count < totalCount {
                        HackageLoadMoreRow(
                            shownCount: results.count,
                            totalCount: totalCount,
                            action: onLoadMore
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        selectedPackage == HackageBookmarkKey.filterId
                            ? "已收藏全量签名"
                            : (totalCount > results.count
                                ? "已显示 \(results.count) / \(totalCount)"
                                : "全量签名结果"),
                        countText: "\(results.count)"
                    )
                }
            }
        }
        .studioSidebarStyle()
    }
}

private struct HackagePackagesScopeList: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let isIndexLoaded: Bool
    let results: [HackageIndexPackage]
    let totalCount: Int
    let selectedCategory: String
    let searchText: String
    let onSelect: (HackageIndexPackage) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    private var activeIndexPackageId: String? {
        store.selectedIndexPackage?.id ?? (searchText.isEmpty ? results.first?.id : nil)
    }

    var body: some View {
        List {
            if !isIndexLoaded {
                Section {
                    HackageSidebarLoadingRow(
                        message: "正在后台解码 Hackage 热门包目录…",
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            } else if results.isEmpty {
                Section {
                    if selectedCategory == HackageBookmarkKey.filterId {
                        StudioSidebarEmptyState(
                            systemImage: "bookmark",
                            title: "暂无收藏生态包",
                            message: "在右侧详情页点击书签图标，即可固定常用 Hackage 生态包。",
                            resetLabel: "查看全部"
                        ) {
                            onResetBookmarks()
                        }
                    } else {
                        StudioSidebarEmptyState(
                            systemImage: "shippingbox",
                            title: "未找到匹配生态包",
                            message: "尝试更换关键词或切换全部分类。",
                            resetLabel: "重置筛选"
                        ) {
                            onResetFilters()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(results) { pkg in
                        let isSelected = activeIndexPackageId == pkg.id
                        let isBookmarked = store.isHackageBookmarked(HackageBookmarkKey.package(pkg.id))
                        HackageSidebarRow(
                            title: pkg.name,
                            subtitle: pkg.synopsis.isEmpty ? pkg.category : pkg.synopsis,
                            trailingText: "v\(pkg.version)",
                            isSelected: isSelected,
                            isBookmarked: isBookmarked,
                            action: { onSelect(pkg) }
                        )
                    }

                    if results.count < totalCount {
                        HackageLoadMoreRow(
                            shownCount: results.count,
                            totalCount: totalCount,
                            action: onLoadMore
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        selectedCategory == HackageBookmarkKey.filterId
                            ? "已收藏生态包"
                            : (totalCount > results.count
                                ? "已显示 \(results.count) / \(totalCount)"
                                : "热门生态包"),
                        countText: "\(results.count)"
                    )
                }
            }
        }
        .studioSidebarStyle()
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

    let shownCount: Int
    let totalCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text("加载更多（已显示 \(shownCount) / \(totalCount)）")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 8, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("加载更多结果，当前已显示 \(shownCount) 项，共 \(totalCount) 项")
    }
}

private struct HackageSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let subtitle: String
    let trailingText: String?
    let isSelected: Bool
    let isBookmarked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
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

                    Text(subtitle)
                        .font(EditorialFonts.scaled(12, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isBookmarked {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accent.opacity(0.88))
                        .accessibilityHidden(true)
                }

                if let trailingText, !trailingText.isEmpty {
                    Text(trailingText)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 2.5)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Process-Wide Thread-Safe Syntax Warm Tracker (Zero Cold Highlight Spike on Pre-Mount or Category Switch)

private enum HackageSyntaxWarmTracker {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var warmedKeys: Set<String> = []
        var warmedCuratedBatchCount: Int = 0
    }

    private static let box = Box()

    static func isWarm(_ key: String) -> Bool {
        box.lock.lock()
        let hit = box.warmedKeys.contains(key)
        box.lock.unlock()
        return hit
    }

    static func markWarm(_ key: String) {
        box.lock.lock()
        if box.warmedKeys.count > 512 {
            box.warmedKeys.removeAll(keepingCapacity: true)
        }
        box.warmedKeys.insert(key)
        box.lock.unlock()
    }

    /// Quietly pre-warms curated Hackage syntax highlights (declaration, example code, and laws)
    /// plus inline Markdown summaries off-main-thread when Hackage opens, prioritizing the first
    /// visible curated entries so tapping curated items or switching categories never blocks `@MainActor`.
    static func prewarmCuratedBatchIfNeeded(signatures: [HackageSignature]) {
        let total = signatures.count
        guard total > 0 else { return }

        box.lock.lock()
        let alreadyScheduled = box.warmedCuratedBatchCount >= total
        if !alreadyScheduled {
            box.warmedCuratedBatchCount = total
        }
        box.lock.unlock()

        guard !alreadyScheduled else { return }

        Task.detached(priority: .utility) {
            for sig in signatures {
                let key = "curated-\(sig.id)"
                if !isWarm(key) {
                    _ = HaskellSyntaxHighlighter.highlight(sig.signature)
                    if let example = sig.example, !example.isEmpty {
                        _ = HaskellSyntaxHighlighter.highlight(example)
                    }
                    if let laws = sig.laws {
                        for law in laws where !law.equation.isEmpty {
                            _ = HaskellSyntaxHighlighter.highlight(law.equation)
                        }
                    }
                    _ = EditorialInlineMarkdown.attributedString(sig.summary, codePointSize: 16)
                    if let pitfall = sig.pitfall, !pitfall.isEmpty {
                        _ = EditorialInlineMarkdown.attributedString(pitfall, codePointSize: 14.5)
                    }
                    markWarm(key)
                }
            }
        }
    }

    /// Quietly pre-warms the default first full-index signature once `hackage_index.json` finishes loading.
    static func prewarmIndexSignatureIfNeeded(_ item: HackageIndexSignature?) {
        guard let item else { return }
        let key = "index-\(item.id)"
        guard !isWarm(key) else { return }

        let decl = item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
        Task.detached(priority: .utility) {
            _ = HaskellSyntaxHighlighter.highlight(decl)
            markWarm(key)
        }
    }
}

// MARK: - Hackage Detail View (Keep-Alive Scope ZStack + Pure-GPU 0.16s Cross-Fade)

public struct HackageDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var mountedScopes: Set<HackageBrowseScope> = [.curated]

    public init() {}

    public var body: some View {
        ZStack {
            if mountedScopes.contains(.curated) || store.hackageScope == .curated {
                HackageCuratedDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .curated, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.indexSignatures) || store.hackageScope == .indexSignatures {
                HackageIndexSignatureDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .indexSignatures, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.packages) || store.hackageScope == .packages {
                HackagePackageDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .packages, isDetail: true))
                    .transition(.opacity)
            }
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .easeOut(duration: 0.16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            HackageWebToolbarContent()
        }
        .onAppear {
            if !mountedScopes.contains(store.hackageScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(store.hackageScope)
                }
            }
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageScope) { _, newScope in
            if !mountedScopes.contains(newScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(newScope)
                }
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
        .task(id: repository.hackageSignatures.count) {
            guard !repository.hackageSignatures.isEmpty else { return }
            HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
        }
        .task(id: store.hackageScope) {
            if store.hackageScope != .curated,
               !repository.isHackageIndexLoaded,
               !repository.isLoadingHackageIndex {
                await repository.loadHackageIndexIfNeeded()
            }
        }
    }
}

// MARK: - Isolated Keep-Alive Detail Slots (Zero Cross-Scope Invalidation & Persistent Scroll Chrome)

private struct HackageCuratedDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var warmedKey: String? = nil

    private var selectedCurated: HackageSignature? {
        if let id = store.selectedCuratedSignatureId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return repository.hackageSignatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        StudioHaptics.selection()
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        store.showHud(
            icon: nowBookmarked ? "bookmark.fill" : "bookmark",
            message: nowBookmarked ? "已收藏 \(displayName)" : "已取消收藏 \(displayName)",
            tone: nowBookmarked ? .accent : .neutral
        )
    }

    var body: some View {
        Group {
            if let sig = selectedCurated {
                let key = "curated-\(sig.id)"
                let isReady = warmedKey != nil || HackageSyntaxWarmTracker.isWarm(key)
                if isReady {
                    let bookmarkKey = HackageBookmarkKey.curated(sig.id)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear
                                    .frame(height: 0)
                                    .id("hackage_curated_top")

                                ZStack(alignment: .topLeading) {
                                    CuratedSignatureDocView(
                                        signature: sig,
                                        isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                        relatedChapters: repository.relatedChapters(forHackageId: sig.id, name: sig.name),
                                        relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: sig.name),
                                        onToggleBookmark: {
                                            toggleBookmark(key: bookmarkKey, displayName: sig.name)
                                        },
                                        onOpenChapter: { chapterId in
                                            StudioHaptics.tap()
                                            store.jumpToChapter(chapterId)
                                        },
                                        onOpenTypeclass: { nodeId in
                                            StudioHaptics.tap()
                                            store.jumpToTypeclass(nodeId)
                                        },
                                        onExploreFullIndex: {
                                            StudioHaptics.tap()
                                            store.hackageScope = .indexSignatures
                                            store.hackageSearchQuery = sig.name
                                            store.hackageJumpNonce &+= 1
                                            store.showHud(
                                                icon: "magnifyingglass",
                                                message: "在全量索引中检索 \(sig.name)",
                                                tone: .accent
                                            )
                                        }
                                    )
                                    .id(sig.id)
                                    .transition(.opacity)
                                }
                                .transaction(value: sig.id) { tx in
                                    if reduceMotion {
                                        tx.animation = nil
                                    } else {
                                        tx.disablesAnimations = false
                                        tx.animation = .easeOut(duration: 0.15)
                                    }
                                }
                            }
                        }
                        .onChange(of: sig.id) { _, _ in
                            proxy.scrollTo("hackage_curated_top", anchor: .top)
                        }
                    }
                } else {
                    // Cold background pre-mount in flight (~1ms); keeps launch at 0ms main thread
                    Color.clear
                }
            } else {
                HackageEmptyDetailView(
                    message: "从左侧目录选择任意签名以查看类型声明、语义与代数定律。",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: selectedCurated?.id) {
            await prewarmCuratedIfNeeded()
        }
    }

    private func prewarmCuratedIfNeeded() async {
        guard let sig = selectedCurated else { return }
        let key = "curated-\(sig.id)"
        if HackageSyntaxWarmTracker.isWarm(key) {
            if warmedKey != key {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    warmedKey = key
                }
            }
            return
        }

        var snippets: [String] = [sig.signature]
        if let example = sig.example, !example.isEmpty {
            snippets.append(example)
        }
        if let laws = sig.laws {
            for law in laws where !law.equation.isEmpty {
                snippets.append(law.equation)
            }
        }

        let isVisible = store.activeMode == .hackage && store.hackageScope == .curated
        await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            for snippet in snippets {
                _ = HaskellSyntaxHighlighter.highlight(snippet)
            }
        }.value

        HackageSyntaxWarmTracker.markWarm(key)
        guard !Task.isCancelled, selectedCurated?.id == sig.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            warmedKey = key
        }
    }
}

private struct HackageIndexSignatureDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexSignature: HackageIndexSignature? {
        store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        StudioHaptics.selection()
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        store.showHud(
            icon: nowBookmarked ? "bookmark.fill" : "bookmark",
            message: nowBookmarked ? "已收藏 \(displayName)" : "已取消收藏 \(displayName)",
            tone: nowBookmarked ? .accent : .neutral
        )
    }

    var body: some View {
        Group {
            if let item = selectedIndexSignature {
                let bookmarkKey = HackageBookmarkKey.indexSignature(item.id)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_index_top")

                            ZStack(alignment: .topLeading) {
                                IndexSignatureDocView(
                                    item: item,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    relatedChapters: repository.relatedChapters(forHackageId: item.symbolName, name: item.symbolName),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: item.symbolName),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: item.symbolName)
                                    },
                                    onOpenChapter: { chapterId in
                                        StudioHaptics.tap()
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        StudioHaptics.tap()
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onFilterPackage: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "line.3.horizontal.decrease.circle",
                                            message: "已筛选 \(pkgName) 包内签名",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(item.id)
                                .transition(.opacity)
                            }
                            .transaction(value: item.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: item.id) { _, _ in
                        proxy.scrollTo("hackage_index_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在后台载入 Hackage 全量签名索引…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    message: "未找到匹配的签名记录。",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackagePackageDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexPackage: HackageIndexPackage? {
        store.selectedIndexPackage ?? repository.hackageIndex.packages.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        StudioHaptics.selection()
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        store.showHud(
            icon: nowBookmarked ? "bookmark.fill" : "bookmark",
            message: nowBookmarked ? "已收藏 \(displayName)" : "已取消收藏 \(displayName)",
            tone: nowBookmarked ? .accent : .neutral
        )
    }

    var body: some View {
        Group {
            if let pkg = selectedIndexPackage {
                let bookmarkKey = HackageBookmarkKey.package(pkg.id)
                let hasIndexedPackageSigs = repository.hackageIndex.corePackages.contains(where: { $0.name == pkg.name })
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_package_top")

                            ZStack(alignment: .topLeading) {
                                IndexPackageDocView(
                                    package: pkg,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    hasIndexedSignatures: hasIndexedPackageSigs,
                                    relatedChapters: repository.relatedChapters(forHackageId: pkg.name, name: pkg.name),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: pkg.name),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: pkg.name)
                                    },
                                    onOpenChapter: { chapterId in
                                        StudioHaptics.tap()
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        StudioHaptics.tap()
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onBrowsePackageSignatures: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "function",
                                            message: "已切换至 \(pkgName) 签名列表",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(pkg.id)
                                .transition(.opacity)
                            }
                            .transaction(value: pkg.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: pkg.id) { _, _ in
                        proxy.scrollTo("hackage_package_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在后台载入 Hackage 热门生态包目录…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    message: "未找到匹配的 Hackage 生态包。",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageLoadingDetailView: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageEmptyDetailView: View {
    let message: String
    let palette: EditorialPalette

    var body: some View {
        ContentUnavailableView {
            Label("Hackage 参考手册", systemImage: "books.vertical")
        } description: {
            Text(message)
        }
        .foregroundStyle(palette.secondaryInk)
    }
}

// MARK: - Quiet Editorial Bookmark Toggle & Reverse Cross-Links Section

private struct HackageBookmarkButton: View {
    @Environment(\.editorialPalette) private var palette

    let isBookmarked: Bool
    let itemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isBookmarked ? palette.accent : palette.secondaryInk)
                .frame(width: 36, height: 36)
                .background(
                    Circle()
                        .fill(isBookmarked ? palette.accentTint : palette.folio)
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isBookmarked ? palette.accent.opacity(0.35) : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(isBookmarked ? "取消收藏 \(itemName)" : "收藏 \(itemName)")
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

private struct HackageReverseLinksSection: View {
    @Environment(\.editorialPalette) private var palette

    let chapters: [Chapter]
    let typeclasses: [TypeclassNode]
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void

    var body: some View {
        if !chapters.isEmpty || !typeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "延伸精读")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(chapters) { chapter in
                            Button {
                                onOpenChapter(chapter.id)
                            } label: {
                                Label("Ch.\(String(format: "%02d", chapter.id)) · \(chapter.title)", systemImage: "book.closed")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                        }

                        ForEach(typeclasses) { node in
                            Button {
                                onOpenTypeclass(node.id)
                            } label: {
                                Label(node.id, systemImage: "point.3.connected.trianglepath.dotted")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        }
                    }
                    .padding(.trailing, 16)
                }
            }
        }
    }
}

// MARK: - Studio Reference View: Curated Signature

private struct CuratedSignatureDocView: View {
    let signature: HackageSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onExploreFullIndex: () -> Void
    private let highlightedLawsById: [String: AttributedString]

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        signature: HackageSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onExploreFullIndex: @escaping () -> Void
    ) {
        self.signature = signature
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onExploreFullIndex = onExploreFullIndex
        if let laws = signature.laws, !laws.isEmpty {
            var map: [String: AttributedString] = [:]
            map.reserveCapacity(laws.count)
            for law in laws {
                map[law.id] = HaskellSyntaxHighlighter.highlight(law.equation)
            }
            self.highlightedLawsById = map
        } else {
            self.highlightedLawsById = [:]
        }
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: signature.module, symbol: signature.name)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var metadataLine: String {
        var parts: [String] = [
            HackageLabels.curatedCategory(signature.category),
            signature.module
        ]
        if !isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
            parts.append(HackageLabels.conciseComplexity(complexity))
        }
        return parts.joined(separator: "  ·  ")
    }

    private var heroTitleSize: CGFloat {
        let count = signature.name.count
        if count <= 14 {
            return isRegularWidth ? 42 : 30
        } else if count <= 26 {
            return isRegularWidth ? 32 : 24
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Sculpted Architectural Header & Hero Signature Plate
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text(metadataLine)
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }

                            Text(signature.name)
                                .font(EditorialFonts.scaledCode(heroTitleSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        HStack(alignment: .center, spacing: 10) {
                            if isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("复杂度")
                                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                    Text(HackageLabels.conciseComplexity(complexity))
                                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.ink)
                                        .contentTransition(.numericText())
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.folio, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }

                            HackageBookmarkButton(
                                isBookmarked: isBookmarked,
                                itemName: signature.name,
                                action: onToggleBookmark
                            )
                        }
                    }

                    HeroDeclarationPlate(
                        declaration: signature.signature,
                        importLine: importStatement
                    )
                }

                // 语义直觉 (Open editorial prose on studio canvas)
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "语义直觉")

                    EditorialInlineText(
                        signature.summary,
                        font: EditorialFonts.leadProse,
                        color: palette.ink,
                        codePointSize: 16,
                        lineSpacing: 8
                    )
                    .textSelection(.enabled)
                }

                // 范式示例
                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "范式示例")

                        CodePlateView(
                            title: "\(signature.name) 使用范式",
                            code: example
                        )
                    }
                }

                // 工程避坑
                if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "工程避坑")

                        PitfallCalloutView(
                            title: signature.name,
                            body: pitfall
                        )
                    }
                }

                // 代数定律 (Clean hairline-ruled Swiss specification table)
                if let laws = signature.laws, !laws.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        EditorialSectionHeader(title: "代数定律（\(laws.count) 条）")

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(laws.enumerated()), id: \.element.id) { index, law in
                                HStack(alignment: .top, spacing: 16) {
                                    Text(String(format: "%02d", index + 1))
                                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.secondaryInk)
                                        .frame(minWidth: max(26, fontScale.scaledCodePoints(26)), minHeight: 24)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(palette.linen)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 0.9 : 0.5)
                                        )
                                        .padding(.top, 1)

                                    VStack(alignment: .leading, spacing: 10) {
                                        EditorialInlineText(
                                            law.name,
                                            font: EditorialFonts.cardTitle,
                                            color: palette.ink,
                                            codePointSize: 15,
                                            lineSpacing: 2,
                                            showCodeBackground: false
                                        )

                                        ScrollView(.horizontal, showsIndicators: false) {
                                            Text(highlightedLawsById[law.id] ?? AttributedString(law.equation))
                                                .font(EditorialFonts.scaledCodeInline(fontScale))
                                                .foregroundStyle(palette.codeInk)
                                                .textSelection(.enabled)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 10)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(palette.codeWell)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                                        )

                                        EditorialInlineText(
                                            law.explanation,
                                            font: EditorialFonts.captionProse,
                                            color: palette.secondaryInk,
                                            codePointSize: 13.5,
                                            lineSpacing: 5.5
                                        )
                                        .textSelection(.enabled)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)

                                if index < laws.count - 1 {
                                    HairlineDivider()
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .background(palette.folio)
                        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [palette.isDark ? palette.plateTopRim : palette.hairline, palette.hairline],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                                )
                        )
                    }
                }

                // Reverse Cross-Links to Reader Chapters & Typeclasses
                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                // Quiet Cross-Navigation Footer
                HairlineDivider(structural: true)

                HStack(spacing: 12) {
                    Text("在 13,000+ 全量索引中查看同名符号与模块导出")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 8)

                    Button {
                        onExploreFullIndex()
                    } label: {
                        Label("检索 \(signature.name)", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Studio Reference View: Full Index Signature

private struct IndexSignatureDocView: View {
    let item: HackageIndexSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
    }

    private var heroSymbolSize: CGFloat {
        let count = item.symbolName.count
        if count <= 16 {
            return isRegularWidth ? 38 : 28
        } else if count <= 28 {
            return isRegularWidth ? 30 : 23
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text("\(item.packageName)  ·  \(item.moduleName)  ·  \(HackageLabels.indexKindChinese(item.kind))")
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }

                            Text(item.symbolName)
                                .font(EditorialFonts.scaledCode(heroSymbolSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        HackageBookmarkButton(
                            isBookmarked: isBookmarked,
                            itemName: item.symbolName,
                            action: onToggleBookmark
                        )
                    }

                    HeroDeclarationPlate(
                        declaration: fullSignature,
                        importLine: importStatement
                    )
                }

                if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "文档摘要")

                        EditorialInlineText(
                            doc,
                            font: EditorialFonts.leadProse,
                            color: palette.ink,
                            codePointSize: 15.5,
                            lineSpacing: 8
                        )
                        .textSelection(.enabled)
                    }
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                HairlineDivider(structural: true)

                HStack(spacing: 12) {
                    Text("所属包：\(item.packageName)")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 8)

                    Button {
                        onFilterPackage(item.packageName)
                    } label: {
                        Label("筛选 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Studio Reference View: Ecosystem Package

private struct IndexPackageDocView: View {
    let package: HackageIndexPackage
    let isBookmarked: Bool
    let hasIndexedSignatures: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    private var metadataLine: String {
        var parts = ["v\(package.version)", package.category]
        if package.reverseDeps > 0 {
            parts.append("\(package.reverseDeps) 反向依赖")
        }
        parts.append(package.license.isEmpty ? "BSD / MIT" : package.license)
        return parts.joined(separator: "  ·  ")
    }

    private var heroPackageSize: CGFloat {
        if package.name.count <= 16 {
            return isRegularWidth ? 40 : 28
        }
        return isRegularWidth ? 30 : 23
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: 14, height: 3)
                            .accessibilityHidden(true)

                        Text(metadataLine)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    if isRegularWidth {
                        HStack(alignment: .center, spacing: 12) {
                            Text(package.name)
                                .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 12)

                            HackageBookmarkButton(
                                isBookmarked: isBookmarked,
                                itemName: package.name,
                                action: onToggleBookmark
                            )

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                                .fixedSize()
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 12) {
                                Text(package.name)
                                    .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 8)

                                HackageBookmarkButton(
                                    isBookmarked: isBookmarked,
                                    itemName: package.name,
                                    action: onToggleBookmark
                                )
                            }

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                            }
                        }
                    }

                    HairlineDivider(structural: true)
                        .padding(.top, 4)
                }

                if !package.synopsis.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "包简介")

                        EditorialInlineText(
                            package.synopsis,
                            font: EditorialFonts.leadProse,
                            color: palette.ink,
                            codePointSize: 16,
                            lineSpacing: 8
                        )
                        .textSelection(.enabled)
                    }
                }

                CodePlateView(
                    title: "Cabal 依赖声明",
                    code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                    languageLabel: "Cabal"
                )

                VStack(alignment: .leading, spacing: 14) {
                    EditorialSectionHeader(title: "包规格")

                    VStack(spacing: 0) {
                        specRow(label: "最新版本", value: "v\(package.version)")
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "历史发布", value: "\(package.versionCount) 个版本")
                        if package.reverseDeps > 0 {
                            HairlineDivider()
                                .padding(.horizontal, 18)
                            specRow(label: "反向依赖", value: "\(package.reverseDeps) 个包")
                        }
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "生态分类", value: package.category)
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
                    }
                    .background(palette.folio)
                    .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [palette.isDark ? palette.plateTopRim : palette.hairline, palette.hairline],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: palette.isHighContrast ? 1.25 : 0.75
                            )
                    )
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func specRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: fontScale == .large ? 104 : 88, alignment: .leading)

            Text(value)
                .font(EditorialFonts.scaledCode(14, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink)
                .textSelection(.enabled)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }
}

// MARK: - Sculpted Architectural Type Signature Hero Plate (Zero Copy-Button Clutter)

private struct HeroDeclarationPlate: View {
    let declaration: String
    let importLine: String
    private let highlighted: AttributedString

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    init(declaration: String, importLine: String) {
        self.declaration = declaration
        self.importLine = importLine
        self.highlighted = HaskellSyntaxHighlighter.highlight(declaration)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(highlighted)
                    .font(EditorialFonts.scaledCode(17.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(6 * fontScale.codeScaleMultiplier)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HairlineDivider()

            HStack(spacing: 12) {
                Text("IMPORT")
                    .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale))
                    .tracking(0.8)
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityLabel("导入语句")

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(importLine)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .background(palette.codeHeader.opacity(0.60))
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.isDark ? palette.plateTopRim : palette.hairline, palette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .draggable(declaration)
    }
}

// MARK: - Hackage Formatting Helpers

private enum HackageLabels {
    static func curatedCategory(_ raw: String) -> String {
        switch raw.lowercased() {
        case "function": return "核心函数"
        case "typeclass": return "类型类"
        case "foldable": return "Foldable 折叠"
        case "monad": return "Monad 与效应"
        case "containers": return "Containers 容器"
        case "text": return "Text / ByteString"
        case "concurrency": return "并发与 STM"
        case "parsing": return "解析与序列化"
        case "optics": return "Optics / Lens"
        default: return raw
        }
    }

    static func indexKindChinese(_ raw: String) -> String {
        switch raw.lowercased() {
        case "function": return "函数"
        case "typeclass": return "类型类"
        case "data": return "数据类型"
        default: return raw
        }
    }

    static func conciseComplexity(_ raw: String) -> String {
        if let range = raw.range(of: "（") {
            return String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        if let range = raw.range(of: "("), range.lowerBound > raw.index(raw.startIndex, offsetBy: min(3, raw.count)) {
            // Keep O(n) intact; only strip trailing parenthetical notes like "O(n) (fused)"
            let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if prefix.contains(")") {
                return prefix
            }
        }
        return raw
    }

    static func importStatement(module: String, symbol: String) -> String {
        let primaryChunk = module
            .split(separator: "/")
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? module
        let primaryModule: String = {
            if let paren = primaryChunk.range(of: "(") {
                return String(primaryChunk[..<paren.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return primaryChunk
        }()

        let cleanedSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanedSymbol.contains(" ") {
            if let open = cleanedSymbol.firstIndex(of: "("),
               let close = cleanedSymbol.lastIndex(of: ")"),
               open < close {
                let inside = cleanedSymbol[cleanedSymbol.index(after: open)..<close]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let items = inside
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !items.isEmpty && items.allSatisfy({ !$0.contains(" ") }) {
                    let formattedItems = items.map { item -> String in
                        let isOp = item.first.map { !($0.isLetter || $0 == "_") } ?? false
                        return (isOp && !item.hasPrefix("(")) ? "(\(item))" : item
                    }
                    return "import \(primaryModule) (\(formattedItems.joined(separator: ", ")))"
                }
            }
            return "import \(primaryModule)"
        }

        let isOperator = cleanedSymbol.first.map { !($0.isLetter || $0 == "_") } ?? false
        let formattedSymbol = isOperator && !cleanedSymbol.hasPrefix("(") ? "(\(cleanedSymbol))" : cleanedSymbol
        return "import \(primaryModule) (\(formattedSymbol))"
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

private struct HackageWebToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.openURL) private var openURL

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
