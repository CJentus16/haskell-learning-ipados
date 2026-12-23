import Observation
import SwiftUI

// MARK: - Namespaced Hackage Bookmark Keys & Cross-Column Jump Coordinator

enum HackageBookmarkKey {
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
final class HackageJumpCoordinator {
    static let shared = HackageJumpCoordinator()

    @ObservationIgnored private var lastConsumedNonce: Int = 0
    @ObservationIgnored private var activeTask: Task<Void, Never>?
    @ObservationIgnored var pinnedIndexSignature: HackageIndexSignature?

    var sidebarSyncToken: Int = 0
    var syncedSearchText: String = ""
    var syncedCuratedCategory: String = "ALL"
    var syncedIndexPackage: String = "ALL"
    var syncedIndexKind: String = "ALL"
    var syncedPackageCategory: String = "ALL"
    var syncedCuratedTargetId: String?
    var syncedIndexSignatureTargetId: String?
    @ObservationIgnored var syncedIndexSignatureItems: [HackageIndexSignature]?
    @ObservationIgnored var syncedIndexSignatureMatchTiers: [String: HoogleMatchTier] = [:]
    @ObservationIgnored var syncedIndexSignatureTotalCount: Int?
    @ObservationIgnored var syncedIndexSignatureNeedsFullSearch: Bool = false
    @ObservationIgnored var syncedIndexPackageItems: [HackageIndexPackage]?
    @ObservationIgnored var syncedIndexPackageTotalCount: Int?

    private init() {}

    func clearPinnedIndexSignature() {
        pinnedIndexSignature = nil
    }

    private static func strippedOuterParens(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty && !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private static func parsedCuratedSymbolTokens(from name: String) -> [String] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var tokens: [String] = [trimmed]
        let unwrapped = strippedOuterParens(trimmed)
        if unwrapped != trimmed {
            tokens.append(unwrapped)
        }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/"))
        for piece in trimmed.components(separatedBy: separators) {
            let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                tokens.append(clean)
            }
        }
        return tokens
    }

    private static func sharesLeadingCaseClass(_ lhs: String, _ rhs: String) -> Bool {
        guard let a = lhs.first, let b = rhs.first else { return false }
        if a.isLetter && b.isLetter {
            return a.isUppercase == b.isUppercase
        }
        return !a.isLetter && !b.isLetter
    }

    /// Strict curated jump matcher for incoming `jumpToHackage(query:)` calls:
    /// matches ONLY curated `id`, `name`, or parsed symbol tokens (NEVER incidental substrings
    /// inside `signature` or `summary` such as `"take"` inside `takeExtension`).
    static func bestExactCuratedMatch(for query: String, in items: [HackageSignature]) -> HackageSignature? {
        guard !items.isEmpty else { return nil }
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else { return nil }
        let qStripped = strippedOuterParens(qRaw)
        let qLower = qStripped.lowercased()

        // 1. Exact ID match
        if let idMatch = items.first(where: { $0.id.lowercased() == qLower }) {
            return idMatch
        }
        // 2. Case-sensitive exact name or stripped outer parens
        if let exactName = items.first(where: { sig in
            let trimmed = sig.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed == qRaw || strippedOuterParens(trimmed) == qStripped
        }) {
            return exactName
        }
        // 3. Case-sensitive exact parsed symbol token
        if let exactToken = items.first(where: { sig in
            parsedCuratedSymbolTokens(from: sig.name).contains(where: { $0 == qRaw || $0 == qStripped })
        }) {
            return exactToken
        }
        // 4. Case-insensitive exact parsed symbol token ONLY when leading character shares case class
        if let ciToken = items.first(where: { sig in
            parsedCuratedSymbolTokens(from: sig.name).contains(where: { token in
                let tokStripped = strippedOuterParens(token)
                return tokStripped.lowercased() == qLower && sharesLeadingCaseClass(tokStripped, qStripped)
            })
        }) {
            return ciToken
        }
        return nil
    }

    static func bestCuratedMatch(for query: String, in items: [HackageSignature]) -> HackageSignature? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exact = bestExactCuratedMatch(for: query, in: items) {
            return exact
        }
        if let prefixed = items.first(where: { $0.name.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    static func bestIndexSignatureMatch(for query: String, in items: [HackageIndexSignature]) -> HackageIndexSignature? {
        guard !items.isEmpty else { return nil }
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else { return items.first }
        let qStripped = strippedOuterParens(qRaw)
        let qLower = qStripped.lowercased()

        func isExactCaseSensitive(_ sig: HackageIndexSignature) -> Bool {
            sig.symbolName == qRaw || strippedOuterParens(sig.symbolName) == qStripped
        }

        func isExactCaseInsensitive(_ sig: HackageIndexSignature) -> Bool {
            strippedOuterParens(sig.symbolName).lowercased() == qLower
        }

        func isPrefix(_ sig: HackageIndexSignature) -> Bool {
            let lower = strippedOuterParens(sig.symbolName).lowercased()
            return lower.hasPrefix(qLower)
        }

        // Case-sensitive exact: Prelude > base > any
        if let hit = items.first(where: { isExactCaseSensitive($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseSensitive($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseSensitive($0) }) {
            return hit
        }

        // Case-insensitive exact: Prelude > base > any
        if let hit = items.first(where: { isExactCaseInsensitive($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseInsensitive($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseInsensitive($0) }) {
            return hit
        }

        // Prefix: Prelude > base > any
        if let hit = items.first(where: { isPrefix($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isPrefix($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isPrefix($0) }) {
            return hit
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
        packageCategory: String = "ALL",
        curatedTargetId: String? = nil,
        indexSignatureTargetId: String? = nil,
        indexSignatureItems: [HackageIndexSignature]? = nil,
        indexSignatureMatchTiers: [String: HoogleMatchTier] = [:],
        indexSignatureTotalCount: Int? = nil,
        indexSignatureNeedsFullSearch: Bool = false,
        indexPackageItems: [HackageIndexPackage]? = nil,
        indexPackageTotalCount: Int? = nil
    ) {
        syncedSearchText = searchText
        syncedCuratedCategory = curatedCategory
        syncedIndexPackage = indexPackage
        syncedIndexKind = indexKind
        syncedPackageCategory = packageCategory
        syncedCuratedTargetId = curatedTargetId
        syncedIndexSignatureTargetId = indexSignatureTargetId
        syncedIndexSignatureItems = indexSignatureItems
        syncedIndexSignatureMatchTiers = indexSignatureMatchTiers
        syncedIndexSignatureTotalCount = indexSignatureTotalCount
        syncedIndexSignatureNeedsFullSearch = indexSignatureNeedsFullSearch
        syncedIndexPackageItems = indexPackageItems
        syncedIndexPackageTotalCount = indexPackageTotalCount
        sidebarSyncToken &+= 1
    }

    func consumeIfNeeded(store: AppStateStore, repository: CurriculumRepository) {
        let directSig = store.pendingDirectIndexSignature
        let incoming = store.hackageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonceChanged = store.hackageJumpNonce != lastConsumedNonce
        guard directSig != nil || nonceChanged || !incoming.isEmpty else { return }

        lastConsumedNonce = store.hackageJumpNonce

        // 1. Direct index signature jump (e.g. Reader inspector -> `Prelude.take`):
        //    always handled FIRST so curated substring matches or unranked pagination can never hijack it.
        if let directSig {
            handleDirectIndexSignatureJump(directSig, store: store, repository: repository)
            return
        }

        let requestedScope = store.hackageScope
        store.clearHackageSearchQuery()
        pinnedIndexSignature = nil
        activeTask?.cancel()

        // 2. Direct curated ID jump (e.g. `store.jumpToHackageCurated(id:)` from Reader):
        //    clear any stale sidebar filter so the selected signature is visible, highlighted, and scrolled into view.
        if incoming.isEmpty {
            if requestedScope == .curated {
                publishSidebarSync(
                    searchText: "",
                    curatedTargetId: store.selectedCuratedSignatureId
                )
            }
            return
        }

        // 3. Special package filter prefix `pkg:<name>` from Detail views
        if incoming.hasPrefix("pkg:") {
            let pkgName = String(incoming.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pkgName.isEmpty else { return }
            handlePackageFilterJump(pkgName: pkgName, store: store, repository: repository)
            return
        }

        // 4. Synchronous fast path when `.curated` matches an exact curated ID, name, or parsed symbol token
        if requestedScope == .curated,
           let bestCurated = Self.bestExactCuratedMatch(for: incoming, in: repository.hackageSignatures) {
            applyCuratedMatch(bestCurated, incoming: incoming, store: store, repository: repository)
            return
        }

        // 5. Async resolution for `.indexSignatures`, `.packages`, or `.curated` misses (e.g. `take`, `drop`, `Profunctor`)
        resolveAsyncQueryJump(
            incoming: incoming,
            requestedScope: requestedScope,
            store: store,
            repository: repository
        )
    }

    private func handleDirectIndexSignatureJump(
        _ directSig: HackageIndexSignature,
        store: AppStateStore,
        repository: CurriculumRepository
    ) {
        store.pendingDirectIndexSignature = nil
        store.clearHackageSearchQuery()
        activeTask?.cancel()

        pinnedIndexSignature = directSig
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.hackageScope = .indexSignatures
            store.selectedIndexSignature = directSig
        }
        publishSidebarSync(
            searchText: directSig.symbolName,
            indexPackage: "ALL",
            indexKind: "ALL",
            indexSignatureTargetId: directSig.id,
            indexSignatureItems: [directSig],
            indexSignatureTotalCount: 1,
            indexSignatureNeedsFullSearch: true
        )

        // Immediately populate full symbol matches (or await cold index decode first) without flashing unfiltered rows.
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if !repository.isHackageIndexLoaded {
                await repository.loadHackageIndexIfNeeded()
                guard !Task.isCancelled, self.pinnedIndexSignature?.id == directSig.id else { return }
            }
            let idxResult = await repository.searchIndexSignaturesWithTiersAsync(
                query: directSig.symbolName,
                package: "ALL",
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled, self.pinnedIndexSignature?.id == directSig.id else { return }
            var items = idxResult.items
            if !items.contains(where: { $0.id == directSig.id }) {
                items.insert(directSig, at: 0)
            }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.hackageScope = .indexSignatures
                store.selectedIndexSignature = directSig
            }
            self.publishSidebarSync(
                searchText: directSig.symbolName,
                indexPackage: "ALL",
                indexKind: "ALL",
                indexSignatureTargetId: directSig.id,
                indexSignatureItems: items,
                indexSignatureMatchTiers: idxResult.matchTiersById,
                indexSignatureTotalCount: max(idxResult.totalCount, items.count),
                indexSignatureNeedsFullSearch: false
            )
        }
    }

    private func handlePackageFilterJump(
        pkgName: String,
        store: AppStateStore,
        repository: CurriculumRepository
    ) {
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if !repository.isHackageIndexLoaded {
                await repository.loadHackageIndexIfNeeded()
            }
            guard !Task.isCancelled else { return }

            let pkgResult = await repository.searchIndexSignaturesWithTiersAsync(
                query: "",
                package: pkgName,
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let first = pkgResult.items.first {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.hackageScope = .indexSignatures
                    store.selectedIndexSignature = first
                }
                publishSidebarSync(
                    searchText: "",
                    indexPackage: pkgName,
                    indexSignatureTargetId: first.id,
                    indexSignatureItems: pkgResult.items,
                    indexSignatureMatchTiers: pkgResult.matchTiersById,
                    indexSignatureTotalCount: pkgResult.totalCount
                )
                return
            }

            // Non-core package: fall back to searching the package name across all indexed signatures
            let fallback = await repository.searchIndexSignaturesWithTiersAsync(
                query: pkgName,
                package: "ALL",
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }
            let best = Self.bestIndexSignatureMatch(for: pkgName, in: fallback.items)
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.hackageScope = .indexSignatures
                if let best {
                    store.selectedIndexSignature = best
                }
            }
            if !fallback.items.isEmpty {
                publishSidebarSync(
                    searchText: pkgName,
                    indexSignatureTargetId: best?.id,
                    indexSignatureItems: fallback.items,
                    indexSignatureMatchTiers: fallback.matchTiersById,
                    indexSignatureTotalCount: fallback.totalCount
                )
            } else {
                publishSidebarSync(searchText: "", indexPackage: pkgName)
            }
        }
    }

    private func applyCuratedMatch(
        _ bestCurated: HackageSignature,
        incoming: String,
        store: AppStateStore,
        repository: CurriculumRepository
    ) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.hackageScope = .curated
            store.selectedCuratedSignatureId = bestCurated.id
        }
        let curatedSearchHits = repository.searchCuratedSignatures(query: incoming, category: "ALL")
        let syncQuery = curatedSearchHits.contains(where: { $0.id == bestCurated.id }) ? incoming : ""
        publishSidebarSync(searchText: syncQuery, curatedTargetId: bestCurated.id)
    }

    private func resolveAsyncQueryJump(
        incoming: String,
        requestedScope: HackageBrowseScope,
        store: AppStateStore,
        repository: CurriculumRepository
    ) {
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            if requestedScope == .curated && repository.hackageSignatures.isEmpty {
                await repository.ensureCoreSecondaryLoaded()
                guard !Task.isCancelled else { return }
                if let bestCurated = Self.bestExactCuratedMatch(for: incoming, in: repository.hackageSignatures) {
                    applyCuratedMatch(bestCurated, incoming: incoming, store: store, repository: repository)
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
                let best = Self.bestPackageMatch(for: incoming, in: pkgResult.items)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.hackageScope = .packages
                    if let best {
                        store.selectedIndexPackage = best
                    }
                }
                publishSidebarSync(
                    searchText: incoming,
                    indexPackageItems: pkgResult.items,
                    indexPackageTotalCount: pkgResult.totalCount
                )
                return
            }

            // Try full Hoogle signature index first
            let idxResult = await repository.searchIndexSignaturesWithTiersAsync(
                query: incoming,
                package: "ALL",
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let bestSig = Self.bestIndexSignatureMatch(for: incoming, in: idxResult.items) {
                pinnedIndexSignature = bestSig
                var items = idxResult.items
                if !items.contains(where: { $0.id == bestSig.id }) {
                    items.insert(bestSig, at: 0)
                }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.hackageScope = .indexSignatures
                    store.selectedIndexSignature = bestSig
                }
                publishSidebarSync(
                    searchText: incoming,
                    indexSignatureTargetId: bestSig.id,
                    indexSignatureItems: items,
                    indexSignatureMatchTiers: idxResult.matchTiersById,
                    indexSignatureTotalCount: max(idxResult.totalCount, items.count)
                )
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
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.hackageScope = .packages
                    store.selectedIndexPackage = bestPkg
                }
                publishSidebarSync(
                    searchText: incoming,
                    indexPackageItems: pkgFallback.items,
                    indexPackageTotalCount: pkgFallback.totalCount
                )
                return
            }

            // No matches in any scope: land cleanly on `.indexSignatures` with query visible
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.hackageScope = .indexSignatures
            }
            publishSidebarSync(
                searchText: incoming,
                indexSignatureItems: [],
                indexSignatureTotalCount: 0
            )
        }
    }
}

// MARK: - Per-Row @Observable Selection & Bookmark Isolation (120fps O(1) Invalidation)

/// Narrowly-scoped per-row `@Observable` leaf box for Hackage sidebar rows.
/// Tapping row B while row A is selected mutates ONLY 2 leaf boxes out of 60–1,500 rows,
/// guaranteeing O(1) SwiftUI invalidation and locked 120fps scrolling/selection.
@MainActor
@Observable
final class HackageSidebarRowState {
    var isSelected: Bool
    var isBookmarked: Bool
    /// Incremented strictly on live interactive selection (`false -> true`) so the one-shot
    /// concentric architectural pulse fires on tap without re-triggering on cell reuse.
    var selectionPulseToken: Int = 0
    /// Incremented strictly on live bookmark addition (`false -> true`) so the bookmark glyph
    /// plays its crisp micro-bounce spring without bouncing during scroll reuse.
    var bookmarkBounceToken: Int = 0

    init(isSelected: Bool = false, isBookmarked: Bool = false) {
        self.isSelected = isSelected
        self.isBookmarked = isBookmarked
    }
}

/// Non-observable Hackage sidebar selection & bookmark coordinator.
/// Never triggers `HackageSidebarView.body` or scope `List` re-evaluation on row tap or bookmark toggle;
/// pushes O(1) delta updates strictly to affected `HackageSidebarRowState` leaf boxes.
@MainActor
final class HackageSidebarSelectionStore {
    private var rowStates: [String: HackageSidebarRowState] = [:]
    private var selectedKeyByScope: [HackageBrowseScope: String] = [:]
    private var syncedBookmarks: Set<String> = []
    private var hasHydratedBookmarks: Bool = false

    init() {}

    static func namespacedKey(scope: HackageBrowseScope, id: String) -> String {
        switch scope {
        case .curated:
            return HackageBookmarkKey.curated(id)
        case .indexSignatures:
            return HackageBookmarkKey.indexSignature(id)
        case .packages:
            return HackageBookmarkKey.package(id)
        }
    }

    func isAlreadySelected(scope: HackageBrowseScope, id: String?) -> Bool {
        let key = id.map { Self.namespacedKey(scope: scope, id: $0) }
        guard selectedKeyByScope[scope] == key else { return false }
        if let key, let box = rowStates[key], !box.isSelected {
            return false
        }
        return true
    }

    func hasMatchingBookmarks(_ bookmarks: Set<String>) -> Bool {
        hasHydratedBookmarks && syncedBookmarks == bookmarks
    }

    func rowState(scope: HackageBrowseScope, id: String) -> HackageSidebarRowState {
        let key = Self.namespacedKey(scope: scope, id: id)
        if let existing = rowStates[key] {
            return existing
        }
        let created = HackageSidebarRowState(
            isSelected: selectedKeyByScope[scope] == key,
            isBookmarked: syncedBookmarks.contains(key)
        )
        rowStates[key] = created
        return created
    }

    func syncSelection(scope: HackageBrowseScope, id: String?, emitPulse: Bool) {
        let nextKey = id.map { Self.namespacedKey(scope: scope, id: $0) }
        let prevKey = selectedKeyByScope[scope]

        if prevKey == nextKey {
            if let nextKey, let box = rowStates[nextKey], !box.isSelected {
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

        selectedKeyByScope[scope] = nextKey

        let applyDelta = {
            if let prevKey, let prevBox = self.rowStates[prevKey], prevBox.isSelected {
                prevBox.isSelected = false
            }
            if let nextKey, let nextBox = self.rowStates[nextKey] {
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

    func syncBookmarks(_ nextBookmarks: Set<String>, emitBounce: Bool) {
        if !hasHydratedBookmarks {
            syncedBookmarks = nextBookmarks
            hasHydratedBookmarks = true
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                for (key, box) in rowStates {
                    let bookmarked = nextBookmarks.contains(key)
                    if box.isBookmarked != bookmarked {
                        box.isBookmarked = bookmarked
                    }
                }
            }
            return
        }

        let delta = syncedBookmarks.symmetricDifference(nextBookmarks)
        guard !delta.isEmpty else { return }
        syncedBookmarks = nextBookmarks

        for key in delta {
            guard let box = rowStates[key] else { continue }
            let nowBookmarked = nextBookmarks.contains(key)
            if box.isBookmarked != nowBookmarked {
                box.isBookmarked = nowBookmarked
            }
            if emitBounce && nowBookmarked {
                box.bookmarkBounceToken &+= 1
            }
        }
    }
}

/// Zero-layout bridge observing `AppStateStore` Hackage selections & bookmarks so
/// `HackageSidebarView.body` and its 3 keep-alive `List`s NEVER invalidate on row tap.
struct HackageSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store

    let selectionStore: HackageSidebarSelectionStore
    let defaultCuratedId: String?
    let defaultIndexSignatureId: String?
    let defaultIndexPackageId: String?

    init(
        selectionStore: HackageSidebarSelectionStore,
        defaultCuratedId: String?,
        defaultIndexSignatureId: String?,
        defaultIndexPackageId: String?
    ) {
        self.selectionStore = selectionStore
        self.defaultCuratedId = defaultCuratedId
        self.defaultIndexSignatureId = defaultIndexSignatureId
        self.defaultIndexPackageId = defaultIndexPackageId
    }

    var body: some View {
        let resolvedCuratedId = store.selectedCuratedSignatureId ?? defaultCuratedId
        let resolvedIndexSignatureId = store.selectedIndexSignature?.id ?? defaultIndexSignatureId
        let resolvedIndexPackageId = store.selectedIndexPackage?.id ?? defaultIndexPackageId
        let bookmarks = store.bookmarkedHackageIds

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncBookmarks(bookmarks, emitBounce: false)
                selectionStore.syncSelection(scope: .curated, id: resolvedCuratedId, emitPulse: false)
                selectionStore.syncSelection(scope: .indexSignatures, id: resolvedIndexSignatureId, emitPulse: false)
                selectionStore.syncSelection(scope: .packages, id: resolvedIndexPackageId, emitPulse: false)
            }
            .onChange(of: resolvedCuratedId) { _, nextId in
                guard !selectionStore.isAlreadySelected(scope: .curated, id: nextId) else { return }
                selectionStore.syncSelection(scope: .curated, id: nextId, emitPulse: true)
            }
            .onChange(of: resolvedIndexSignatureId) { _, nextId in
                guard !selectionStore.isAlreadySelected(scope: .indexSignatures, id: nextId) else { return }
                selectionStore.syncSelection(scope: .indexSignatures, id: nextId, emitPulse: true)
            }
            .onChange(of: resolvedIndexPackageId) { _, nextId in
                guard !selectionStore.isAlreadySelected(scope: .packages, id: nextId) else { return }
                selectionStore.syncSelection(scope: .packages, id: nextId, emitPulse: true)
            }
            .onChange(of: bookmarks) { _, nextBookmarks in
                guard !selectionStore.hasMatchingBookmarks(nextBookmarks) else { return }
                selectionStore.syncBookmarks(nextBookmarks, emitBounce: true)
            }
    }
}
