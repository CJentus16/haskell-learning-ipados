import Observation
import SwiftUI

// MARK: - Bounded 128-Entry Thread-Safe LRU Syntax Highlight Cache (1-Frame Declaration Render)

final class HackageDeclarationHighlightCache: @unchecked Sendable {
    static let shared = HackageDeclarationHighlightCache(capacity: 128)

    private final class Node {
        let key: String
        var value: AttributedString
        weak var prev: Node?
        var next: Node?

        init(key: String, value: AttributedString) {
            self.key = key
            self.value = value
        }
    }

    private let capacity: Int
    private let lock = NSLock()
    private var table: [String: Node] = [:]
    private var head: Node?
    private var tail: Node?

    init(capacity: Int = 128) {
        self.capacity = max(1, capacity)
        self.table.reserveCapacity(self.capacity + 1)
    }

    func cached(_ code: String) -> AttributedString? {
        guard !code.isEmpty else { return AttributedString("") }
        lock.lock()
        defer { lock.unlock() }
        guard let node = table[code] else { return nil }
        moveToHeadLocked(node)
        return node.value
    }

    func highlight(_ code: String) -> AttributedString {
        guard !code.isEmpty else { return AttributedString("") }

        lock.lock()
        if let hit = table[code] {
            moveToHeadLocked(hit)
            let value = hit.value
            lock.unlock()
            return value
        }
        lock.unlock()

        let rendered = HaskellSyntaxHighlighter.highlight(code)

        lock.lock()
        if let existing = table[code] {
            existing.value = rendered
            moveToHeadLocked(existing)
        } else {
            let node = Node(key: code, value: rendered)
            table[code] = node
            insertAtHeadLocked(node)
            if table.count > capacity {
                evictTailLocked()
            }
        }
        lock.unlock()

        return rendered
    }

    func prewarmIfNeeded(_ code: String) {
        guard !code.isEmpty else { return }
        lock.lock()
        let exists = table[code] != nil
        lock.unlock()
        guard !exists else { return }
        _ = highlight(code)
    }

    private func insertAtHeadLocked(_ node: Node) {
        node.prev = nil
        node.next = head
        head?.prev = node
        head = node
        if tail == nil {
            tail = node
        }
    }

    private func moveToHeadLocked(_ node: Node) {
        guard head !== node else { return }
        let prevNode = node.prev
        let nextNode = node.next
        prevNode?.next = nextNode
        nextNode?.prev = prevNode
        if tail === node {
            tail = prevNode
        }
        node.prev = nil
        node.next = head
        head?.prev = node
        head = node
    }

    private func evictTailLocked() {
        guard let victim = tail else { return }
        table.removeValue(forKey: victim.key)
        let newTail = victim.prev
        newTail?.next = nil
        victim.prev = nil
        victim.next = nil
        tail = newTail
        if tail == nil {
            head = nil
        }
    }
}

// MARK: - Process-Wide Thread-Safe Syntax Warm Tracker (Stage 1 Prewarm + Zero Cold Highlight Spike)

final class HackageSyntaxWarmTracker: @unchecked Sendable {
    static let shared = HackageSyntaxWarmTracker()

    private let lock = NSLock()
    private var warmedKeys: Set<String> = []
    private var warmedCuratedBatchCount: Int = 0

    private init() {}

    func isWarm(_ key: String) -> Bool {
        lock.lock()
        let hit = warmedKeys.contains(key)
        lock.unlock()
        return hit
    }

    func markWarm(_ key: String) {
        lock.lock()
        if warmedKeys.count > 512 {
            warmedKeys.removeAll(keepingCapacity: true)
        }
        warmedKeys.insert(key)
        lock.unlock()
    }

    /// Quietly pre-warms curated Hackage syntax highlights (declaration, example code, and laws)
    /// plus inline Markdown summaries off-main-thread during Stage 1 startup or Hackage open,
    /// so tapping curated items or switching categories never blocks `@MainActor`.
    func prewarmCuratedBatchIfNeeded(signatures: [HackageSignature]) {
        let total = signatures.count
        guard total > 0 else { return }

        lock.lock()
        let alreadyScheduled = warmedCuratedBatchCount >= total
        if !alreadyScheduled {
            warmedCuratedBatchCount = total
        }
        lock.unlock()

        guard !alreadyScheduled else { return }

        Task.detached(priority: .utility) { [self] in
            let lruCache = HackageDeclarationHighlightCache.shared
            for sig in signatures {
                let key = "curated-\(sig.id)"
                if !self.isWarm(key) {
                    lruCache.prewarmIfNeeded(sig.signature)
                    if let example = sig.example, !example.isEmpty {
                        _ = HaskellSyntaxHighlighter.highlight(example)
                    }
                    if let laws = sig.laws {
                        for law in laws where !law.equation.isEmpty {
                            lruCache.prewarmIfNeeded(law.equation)
                        }
                    }
                    _ = EditorialInlineMarkdown.attributedString(sig.summary, codePointSize: 16)
                    if let pitfall = sig.pitfall, !pitfall.isEmpty {
                        _ = EditorialInlineMarkdown.attributedString(pitfall, codePointSize: 14.5)
                    }
                    self.markWarm(key)
                }
            }
        }
    }

    /// Quietly pre-warms a single full-index signature into the 128-entry declaration LRU cache.
    func prewarmIndexSignatureIfNeeded(_ item: HackageIndexSignature?) {
        guard let item else { return }
        let key = "index-\(item.id)"
        guard !isWarm(key) else { return }

        let decl = item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
        Task.detached(priority: .utility) { [self] in
            HackageDeclarationHighlightCache.shared.prewarmIfNeeded(decl)
            self.markWarm(key)
        }
    }

    /// Quietly pre-warms the leading visible full-index signatures off-main-thread into the
    /// bounded 128-entry LRU cache so tapping any visible row renders in 1 frame.
    func prewarmIndexBatchIfNeeded(signatures: [HackageIndexSignature], limit: Int = 20) {
        guard !signatures.isEmpty, limit > 0 else { return }
        let slice = Array(signatures.prefix(limit))
        Task.detached(priority: .utility) { [self] in
            let lruCache = HackageDeclarationHighlightCache.shared
            for item in slice {
                let key = "index-\(item.id)"
                guard !self.isWarm(key) else { continue }
                let decl = item.typeSignature.isEmpty
                    ? "\(item.kind) \(item.symbolName)"
                    : "\(item.symbolName) :: \(item.typeSignature)"
                lruCache.prewarmIfNeeded(decl)
                self.markWarm(key)
            }
        }
    }

    static func isWarm(_ key: String) -> Bool {
        shared.isWarm(key)
    }

    static func markWarm(_ key: String) {
        shared.markWarm(key)
    }

    static func prewarmCuratedBatchIfNeeded(signatures: [HackageSignature]) {
        shared.prewarmCuratedBatchIfNeeded(signatures: signatures)
    }

    static func prewarmIndexSignatureIfNeeded(_ item: HackageIndexSignature?) {
        shared.prewarmIndexSignatureIfNeeded(item)
    }
}

// MARK: - Hackage Detail View (Atomic Single-Slot Scope Switch + Opaque Canvas Backing)

public struct HackageDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @State private var jumpCoordinator = HackageJumpCoordinator.shared

    public init() {}

    public var body: some View {
        Group {
            switch store.hackageScope {
            case .curated:
                HackageCuratedDetailSlot()
            case .indexSignatures:
                HackageIndexSignatureDetailSlot()
            case .packages:
                HackagePackageDetailSlot()
            }
        }
        .transaction(value: store.hackageScope) { tx in
            tx.disablesAnimations = true
            tx.animation = nil
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .toolbar {
            HackageWebToolbarContent()
        }
        .onAppear {
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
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
        .task(id: repository.hackageSignatures.count) {
            guard !repository.hackageSignatures.isEmpty else { return }
            HackageSyntaxWarmTracker.shared.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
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

// MARK: - Isolated Keep-Alive Detail Slots (Instant In-Place Updates + Persistent Scroll Chrome)

private struct HackageCuratedDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @State private var warmedKey: String? = nil

    private var selectedCurated: HackageSignature? {
        if let id = store.selectedCuratedSignatureId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return repository.hackageSignatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已收藏 \(displayName)",
            removedMessage: "已取消收藏 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let sig = selectedCurated {
                let key = "curated-\(sig.id)"
                let isReady = warmedKey != nil || HackageSyntaxWarmTracker.shared.isWarm(key)
                if isReady {
                    let bookmarkKey = HackageBookmarkKey.curated(sig.id)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear
                                    .frame(height: 0)
                                    .id("hackage_curated_top")

                                CuratedSignatureDocView(
                                    signature: sig,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    relatedChapters: repository.relatedChapters(forHackageId: sig.id, name: sig.name),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: sig.name),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: sig.name)
                                    },
                                    onOpenChapter: { chapterId in
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onExploreFullIndex: {
                                        StudioHaptics.tap()
                                        var tx = Transaction()
                                        tx.disablesAnimations = true
                                        withTransaction(tx) {
                                            store.hackageScope = .indexSignatures
                                            store.hackageSearchQuery = sig.name
                                            store.hackageJumpNonce &+= 1
                                        }
                                        store.showHud(
                                            icon: "magnifyingglass",
                                            message: "在全量索引中检索 \(sig.name)",
                                            tone: .accent
                                        )
                                    }
                                )
                                .transaction(value: sig.id) { tx in
                                    tx.disablesAnimations = true
                                    tx.animation = nil
                                }
                            }
                        }
                        .onChange(of: sig.id) { _, _ in
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                proxy.scrollTo("hackage_curated_top", anchor: .top)
                            }
                        }
                    }
                } else {
                    // Cold background pre-mount in flight (~1ms); keeps launch at 0ms main thread
                    Color.clear
                }
            } else {
                HackageEmptyDetailView(
                    title: "未选择签名",
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .task(id: selectedCurated?.id) {
            await prewarmCuratedIfNeeded()
        }
    }

    private func prewarmCuratedIfNeeded() async {
        guard let sig = selectedCurated else { return }
        let key = "curated-\(sig.id)"
        if HackageSyntaxWarmTracker.shared.isWarm(key) {
            return
        }

        var declarationSnippets: [String] = [sig.signature]
        let exampleSnippet = sig.example?.isEmpty == false ? sig.example : nil
        if let laws = sig.laws {
            for law in laws where !law.equation.isEmpty {
                declarationSnippets.append(law.equation)
            }
        }

        let isVisible = store.activeMode == .hackage && store.hackageScope == .curated
        await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            let lruCache = HackageDeclarationHighlightCache.shared
            for snippet in declarationSnippets {
                lruCache.prewarmIfNeeded(snippet)
            }
            if let exampleSnippet {
                _ = HaskellSyntaxHighlighter.highlight(exampleSnippet)
            }
        }.value

        HackageSyntaxWarmTracker.shared.markWarm(key)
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

    private var selectedIndexSignature: HackageIndexSignature? {
        store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已收藏 \(displayName)",
            removedMessage: "已取消收藏 \(displayName)"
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

                            IndexSignatureDocView(
                                item: item,
                                isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                relatedChapters: repository.relatedChapters(forHackageId: item.symbolName, name: item.symbolName),
                                relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: item.symbolName),
                                onToggleBookmark: {
                                    toggleBookmark(key: bookmarkKey, displayName: item.symbolName)
                                },
                                onOpenChapter: { chapterId in
                                    store.jumpToChapter(chapterId)
                                },
                                onOpenTypeclass: { nodeId in
                                    store.jumpToTypeclass(nodeId)
                                },
                                onFilterPackage: { pkgName in
                                    StudioHaptics.tap()
                                    var tx = Transaction()
                                    tx.disablesAnimations = true
                                    withTransaction(tx) {
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                    }
                                    store.showHud(
                                        icon: "line.3.horizontal.decrease.circle",
                                        message: "已筛选 \(pkgName) 包内签名",
                                        tone: .accent
                                    )
                                }
                            )
                            .transaction(value: item.id) { tx in
                                tx.disablesAnimations = true
                                tx.animation = nil
                            }
                        }
                    }
                    .onChange(of: item.id) { _, _ in
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            proxy.scrollTo("hackage_index_top", anchor: .top)
                        }
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "载入索引…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: "无匹配签名",
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
    }
}

private struct HackagePackageDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    private var selectedIndexPackage: HackageIndexPackage? {
        store.selectedIndexPackage ?? repository.hackageIndex.packages.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已收藏 \(displayName)",
            removedMessage: "已取消收藏 \(displayName)"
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
                                    store.jumpToChapter(chapterId)
                                },
                                onOpenTypeclass: { nodeId in
                                    store.jumpToTypeclass(nodeId)
                                },
                                onBrowsePackageSignatures: { pkgName in
                                    StudioHaptics.tap()
                                    var tx = Transaction()
                                    tx.disablesAnimations = true
                                    withTransaction(tx) {
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                    }
                                    store.showHud(
                                        icon: "function",
                                        message: "已切换至 \(pkgName) 签名列表",
                                        tone: .accent
                                    )
                                }
                            )
                            .transaction(value: pkg.id) { tx in
                                tx.disablesAnimations = true
                                tx.animation = nil
                            }
                        }
                    }
                    .onChange(of: pkg.id) { _, _ in
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            proxy.scrollTo("hackage_package_top", anchor: .top)
                        }
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "载入生态包…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: "无匹配生态包",
                    systemImage: "shippingbox",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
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
    let title: String
    let systemImage: String
    let palette: EditorialPalette

    var body: some View {
        ContentUnavailableView(title, systemImage: systemImage)
            .foregroundStyle(palette.secondaryInk)
    }
}

// MARK: - Reverse Cross-Links Section

struct HackageReverseLinksSection: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let chapters: [Chapter]
    let typeclasses: [TypeclassNode]
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void

    init(
        chapters: [Chapter],
        typeclasses: [TypeclassNode],
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void
    ) {
        self.chapters = chapters
        self.typeclasses = typeclasses
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
    }

    var body: some View {
        if !chapters.isEmpty || !typeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "延伸精读")

                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(chapters) { chapter in
                            StudioCrossLinkPill(
                                destination: .chapter,
                                title: "Ch.\(String(format: "%02d", chapter.id)) · \(chapter.title)",
                                prominence: .secondary,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                onOpenChapter(chapter.id)
                            }
                        }

                        ForEach(typeclasses) { node in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: node.id,
                                prominence: .secondary,
                                reduceMotion: reduceMotion
                            ) {
                                onOpenTypeclass(node.id)
                            }
                        }
                    }
                    .padding(.trailing, 16)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

// MARK: - Sculpted Architectural Type Signature Hero Plate (Zero Copy-Button Clutter)

struct HeroDeclarationPlate: View {
    let declaration: String
    let importLine: String
    private let highlighted: AttributedString

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    init(declaration: String, importLine: String) {
        self.declaration = declaration
        self.importLine = importLine
        self.highlighted = HackageDeclarationHighlightCache.shared.highlight(declaration)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) {
                Text(highlighted)
                    .font(EditorialFonts.scaledCode(17.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(6 * fontScale.codeScaleMultiplier)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, alignment: .leading)

            HairlineDivider()

            ScrollView(.horizontal) {
                Text(importLine)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("导入语句：\(importLine)")
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(declaration)
    }
}

// MARK: - Hackage Formatting Helpers

enum HackageLabels {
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
        case "class", "typeclass": return "类型类"
        case "data": return "数据类型"
        default: return raw
        }
    }

    static func conciseComplexity(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "（") {
            return String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        if let closeParen = trimmed.firstIndex(of: ")"),
           let noteStart = trimmed.range(of: " (", range: closeParen..<trimmed.endIndex) {
            // Keep Big-O expressions like O(n) or O(log min(i, n-i)) intact;
            // only strip trailing parenthetical prose notes like "O(n) (fused)".
            return String(trimmed[..<noteStart.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return trimmed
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
