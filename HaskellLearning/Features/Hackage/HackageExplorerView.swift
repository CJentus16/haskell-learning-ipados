import Observation
import SwiftUI

// MARK: - Process-Wide Thread-Safe Syntax Warm Tracker (Zero Cold Highlight Spike on Pre-Mount or Category Switch)

enum HackageSyntaxWarmTracker {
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
                                            store.jumpToChapter(chapterId)
                                        },
                                        onOpenTypeclass: { nodeId in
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
                    title: "未选择签名",
                    systemImage: "books.vertical",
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
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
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
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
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

                ScrollView(.horizontal, showsIndicators: false) {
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

            ScrollView(.horizontal, showsIndicators: false) {
                Text(importLine)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("导入语句：\(importLine)")
            }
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
