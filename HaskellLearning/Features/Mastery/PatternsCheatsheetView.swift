import SwiftUI

// MARK: - Pre-Indexed Pattern Sidebar Models

private struct IndexedPatternEntry: Identifiable, Hashable {
    let pattern: FPPatternItem
    let conciseSubtitle: String

    var id: String { pattern.id }
}

private struct PatternCategoryGroup: Identifiable, Hashable {
    let category: String
    let entries: [IndexedPatternEntry]

    var id: String { category }
}

// MARK: - Patterns Sidebar View (Zero-Lag Pinned Header + Flat Virtualized List)

public struct PatternsSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var indexedEntries: [IndexedPatternEntry] = []
    @State private var unfilteredGroups: [PatternCategoryGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]
    @State private var groupedSections: [PatternCategoryGroup] = []
    @State private var filteredCount: Int = 0
    @State private var lastAppliedFilterKey: String = ""
    @State private var cachedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部", count: 0)
    ]

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private var activePatternId: String? {
        store.selectedPatternId ?? allPatterns.first?.id
    }

    private func buildCategoryOptions() -> [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部", count: allPatterns.count)
        ]
        for category in repository.fpPatternCategories {
            options.append(StudioSidebarFilterOption(id: category, title: category))
        }
        return options
    }

    @discardableResult
    private func rebuildIndexIfNeeded() -> Bool {
        let patterns = allPatterns
        guard indexedEntries.count != patterns.count else { return false }

        var built: [IndexedPatternEntry] = []
        built.reserveCapacity(patterns.count)
        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]

        for item in patterns {
            let subtitle = item.enTitle.isEmpty
                ? item.difficulty
                : "\(item.enTitle) · \(item.difficulty)"
            let entry = IndexedPatternEntry(
                pattern: item,
                conciseSubtitle: subtitle
            )
            built.append(entry)
            let cat = item.category
            if buckets[cat] == nil {
                order.append(cat)
                buckets[cat] = []
            }
            buckets[cat, default: []].append(entry)
        }

        let defaultGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let options = buildCategoryOptions()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexedEntries = built
            unfilteredGroups = defaultGroups
            cachedCategoryOptions = options
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }

    private var filterTaskKey: String {
        "\(selectedCategory)|\(searchText)|\(indexedEntries.count)"
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Stationary top header pinned ABOVE `List` (zero `.searchable`, zero `.numericText()`, zero `matchedGeometryEffect`)
            VStack(alignment: .leading, spacing: 9) {
                PatternsSidebarSearchBar(text: $searchText)

                PatternCategoryFilterStrip(
                    options: cachedCategoryOptions,
                    selection: $selectedCategory
                )

                Text("生产级纯函数式范式 · \(filteredCount) / \(allPatterns.count) 篇")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            HairlineDivider()

            List {
                if groupedSections.isEmpty {
                    Section {
                        StudioSidebarEmptyState(
                            systemImage: "square.stack.3d.up",
                            title: "未找到匹配模式",
                            message: "尝试清空搜索词或切换全部分类。",
                            resetLabel: "重置筛选"
                        ) {
                            searchText = ""
                            selectedCategory = "ALL"
                        }
                    }
                } else {
                    ForEach(groupedSections) { group in
                        Section {
                            ForEach(group.entries) { entry in
                                let isSelected = activePatternId == entry.id
                                PatternSidebarRow(
                                    num: entry.pattern.num,
                                    title: entry.pattern.title,
                                    subtitle: entry.conciseSubtitle,
                                    category: entry.pattern.category,
                                    difficulty: entry.pattern.difficulty,
                                    isSelected: isSelected,
                                    action: {
                                        selectPattern(entry.pattern)
                                    }
                                )
                            }
                        } header: {
                            StudioSidebarSectionHeader(group.category, countText: "\(group.entries.count)")
                        }
                    }
                }
            }
            .studioSidebarStyle()
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            let didRebuild = rebuildIndexIfNeeded()
            if didRebuild || lastAppliedFilterKey != filterTaskKey {
                rebuildGroups()
            }
            if store.selectedPatternId == nil, let first = allPatterns.first {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedPatternId = first.id
                }
            }
        }
        .onChange(of: allPatterns.count) { _, _ in
            if rebuildIndexIfNeeded() {
                rebuildGroups()
            }
            if store.selectedPatternId == nil, let first = allPatterns.first {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedPatternId = first.id
                }
            }
        }
        .task(id: filterTaskKey) {
            guard !indexedEntries.isEmpty, filterTaskKey != lastAppliedFilterKey else { return }
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 130_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildGroups()
        }
    }

    private func selectPattern(_ pattern: FPPatternItem) {
        guard store.selectedPatternId != pattern.id else { return }
        StudioHaptics.selection()
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedPatternId = pattern.id
        }
    }

    /// Ranks a matched pattern for search auto-sync (lower is stronger):
    /// 0 = exact id/num/title/enTitle, 1 = prefix match, 2 = title/enTitle/id contains, 3 = body-only match.
    private static func searchMatchRank(for pattern: FPPatternItem, query: String) -> Int {
        let id = pattern.id.lowercased()
        let num = pattern.num.lowercased()
        let title = pattern.title.lowercased()
        let enTitle = pattern.enTitle.lowercased()

        if id == query || num == query || title == query || enTitle == query {
            return 0
        }
        if title.hasPrefix(query) || enTitle.hasPrefix(query) || id.hasPrefix(query) || num.hasPrefix(query) {
            return 1
        }
        if title.contains(query) || enTitle.contains(query) || id.contains(query) {
            return 2
        }
        return 3
    }

    /// Rebuilds grouped sections from pre-lowercased `indexedEntries` inside a non-animated
    /// transaction, and keeps `store.selectedPatternId` synchronized to the strongest match
    /// whenever search or category filtering excludes (or strictly outranks) the active pattern.
    private func rebuildGroups() {
        let taskKey = filterTaskKey
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // O(1) fast path for default unfiltered mount/reset: reuse pre-bucketed groups directly
        if selectedCategory == "ALL" && query.isEmpty {
            let fallbackId = unfilteredGroups.first?.entries.first?.id
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                groupedSections = unfilteredGroups
                filteredCount = indexedEntries.count
                lastAppliedFilterKey = taskKey
                if store.selectedPatternId == nil, let fallbackId {
                    store.selectedPatternId = fallbackId
                }
            }
            return
        }

        // Lazily build lowercased search haystacks ONLY on the first non-empty search query (0ms on Frame 1)
        if !query.isEmpty && searchHaystacksById.count != indexedEntries.count {
            var map: [String: String] = [:]
            map.reserveCapacity(indexedEntries.count)
            for entry in indexedEntries {
                let item = entry.pattern
                let takeaways = item.keyTakeaways.joined(separator: " ")
                map[item.id] = "\(item.id) \(item.num) \(item.title) \(item.enTitle) \(item.category) \(item.summary) \(takeaways)".lowercased()
            }
            searchHaystacksById = map
        }

        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]
        var nextCount = 0
        let currentSelectedId = store.selectedPatternId
        var currentSelectionVisible = false
        var currentSelectionRank: Int? = nil
        var bestRankedId: String? = nil
        var bestRank = Int.max

        for entry in indexedEntries {
            if selectedCategory != "ALL" && entry.pattern.category != selectedCategory {
                continue
            }
            if !query.isEmpty {
                let haystack = searchHaystacksById[entry.id] ?? ""
                if !haystack.contains(query) {
                    continue
                }
                let rank = Self.searchMatchRank(for: entry.pattern, query: query)
                if rank < bestRank {
                    bestRank = rank
                    bestRankedId = entry.id
                }
                if entry.id == currentSelectedId {
                    currentSelectionRank = rank
                }
            }
            let category = entry.pattern.category
            if buckets[category] == nil {
                order.append(category)
                buckets[category] = []
            }
            buckets[category, default: []].append(entry)
            if entry.id == currentSelectedId {
                currentSelectionVisible = true
            }
            nextCount += 1
        }

        let nextGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let targetId: String? = {
            if !query.isEmpty {
                guard let bestRankedId else { return nil }
                if !currentSelectionVisible {
                    return bestRankedId
                }
                if let currentRank = currentSelectionRank, bestRank < currentRank && bestRank <= 2 {
                    return bestRankedId
                }
                return nil
            }
            return currentSelectionVisible ? nil : nextGroups.first?.entries.first?.id
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            groupedSections = nextGroups
            filteredCount = nextCount
            lastAppliedFilterKey = taskKey
            if let targetId, store.selectedPatternId != targetId {
                store.selectedPatternId = targetId
            }
        }
    }
}

// MARK: - Lightweight Zero-Animation Category Filter Pills & Isolated Row

private struct PatternCategoryFilterStrip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    let options: [StudioSidebarFilterOption]
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    let isSelected = selection == option.id
                    Button {
                        guard !isSelected else { return }
                        StudioHaptics.selection()
                        selection = option.id
                    } label: {
                        HStack(spacing: 4) {
                            Text(option.title)
                                .font(EditorialFonts.footnote)
                                .fontWeight(EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ))
                                .lineLimit(1)

                            if let count = option.count {
                                Text("\(count)")
                                    .font(EditorialFonts.monoBadge.monospacedDigit())
                                    .opacity(isSelected ? 0.92 : 0.78)
                            }
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.accent : palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.trailing, 18)
            .padding(.vertical, 1)
        }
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
    }
}

private struct PatternSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let num: String
    let title: String
    let subtitle: String
    let category: String
    let difficulty: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                Text(num)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedInk)
                    .frame(minWidth: 26, minHeight: 24)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? palette.accent : palette.linen)
                    )

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .font(EditorialFonts.scaled(
                            14,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSelected ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        ))
                        .foregroundStyle(isSelected ? palette.accent : palette.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(subtitle)
                        .font(EditorialFonts.scaled(12, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
        .accessibilityLabel("模式 \(num)，\(title)，\(category)，难度\(difficulty)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Off-Main-Thread Prepared Pattern Presentation & Thread-Safe Cache

private struct PreparedPatternCodeBlock: Equatable, Sendable {
    let highlightedCode: AttributedString
    let lineCount: Int
    let lineNumberText: String
    let maxDisplayColumns: Int

    static func build(code: String) -> PreparedPatternCodeBlock {
        var count = 1
        var maxCols = 0
        var current = 0
        for scalar in code.unicodeScalars {
            if scalar == "\n" {
                count += 1
                if current > maxCols { maxCols = current }
                current = 0
            } else {
                current += scalar.value > 0x2E7F ? 2 : 1
            }
        }
        let finalMaxCols = max(maxCols, current)
        let lineNums = count >= 2 ? (1...count).map(String.init).joined(separator: "\n") : ""
        let highlighted = HaskellSyntaxHighlighter.highlight(code)
        return PreparedPatternCodeBlock(
            highlightedCode: highlighted,
            lineCount: count,
            lineNumberText: lineNums,
            maxDisplayColumns: finalMaxCols
        )
    }
}

private struct PreparedPatternPresentation: Equatable, Sendable {
    let patternId: String
    let antiPattern: PreparedPatternCodeBlock
    let idiomatic: PreparedPatternCodeBlock
    let maxPatternCodeColumns: Int
    let relatedTypeclasses: [TypeclassNode]

    static func build(pattern: FPPatternItem, typeclassNodes: [TypeclassNode]) -> PreparedPatternPresentation {
        let anti = PreparedPatternCodeBlock.build(code: pattern.antiPatternCode)
        let idio = PreparedPatternCodeBlock.build(code: pattern.idiomaticCode)

        var matched: [TypeclassNode] = []
        if !typeclassNodes.isEmpty {
            let searchable = "\(pattern.title) \(pattern.enTitle) \(pattern.summary) \(pattern.solutionExplanation) \(pattern.idiomaticCode)"
            var seen: Set<String> = []
            for node in typeclassNodes {
                if searchable.contains(node.id), seen.insert(node.id).inserted {
                    matched.append(node)
                    if matched.count >= 4 { break }
                }
            }
        }

        return PreparedPatternPresentation(
            patternId: pattern.id,
            antiPattern: anti,
            idiomatic: idio,
            maxPatternCodeColumns: max(anti.maxDisplayColumns, idio.maxDisplayColumns),
            relatedTypeclasses: matched
        )
    }
}

private enum PreparedPatternPresentationCache {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var byId: [String: PreparedPatternPresentation] = [:]
    }

    private static let box = Box()

    static func cached(for patternId: String) -> PreparedPatternPresentation? {
        box.lock.lock()
        let hit = box.byId[patternId]
        box.lock.unlock()
        return hit
    }

    static func store(_ presentation: PreparedPatternPresentation) {
        box.lock.lock()
        if box.byId.count >= 64 && box.byId[presentation.patternId] == nil {
            box.byId.removeAll(keepingCapacity: true)
        }
        box.byId[presentation.patternId] = presentation
        box.lock.unlock()
    }
}

// MARK: - Patterns Detail View (Sculptural Swiss-Japanese Editorial Contrast)

public struct PatternsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @State private var preparedPresentation: PreparedPatternPresentation? = nil

    public init() {}

    private var activePattern: FPPatternItem? {
        if let id = store.selectedPatternId,
           let direct = repository.fpPattern(id: id) {
            return direct
        }
        return repository.fpPatterns.first
    }

    private var resolvedPresentation: PreparedPatternPresentation? {
        guard let pattern = activePattern else { return nil }
        if let preparedPresentation, preparedPresentation.patternId == pattern.id {
            return preparedPresentation
        }
        return PreparedPatternPresentationCache.cached(for: pattern.id)
    }

    public var body: some View {
        Group {
            if repository.fpPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入实战模式手册…")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let pattern = activePattern {
                if let presentation = resolvedPresentation {
                    PatternEditorialArticleView(pattern: pattern, presentation: presentation)
                } else {
                    // Building syntax highlights & column metrics off-main-thread (~1ms); 0ms spike on background pre-mount
                    Color.clear
                }
            } else {
                ContentUnavailableView {
                    Label("未选择实战模式", systemImage: "square.stack.3d.up")
                } description: {
                    Text("从左侧目录选择任意模式以查看反模式对比与工程权衡。")
                }
            }
        }
        .studioArchitecturalSettle(activePattern?.id ?? "empty")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: activePattern?.id) {
            await prepareActivePatternIfNeeded()
        }
    }

    private func prepareActivePatternIfNeeded() async {
        guard let pattern = activePattern else { return }
        if let hit = PreparedPatternPresentationCache.cached(for: pattern.id) {
            if preparedPresentation?.patternId != hit.patternId {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    preparedPresentation = hit
                }
            }
            return
        }

        let nodes = repository.typeclassGraph.nodes
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mount runs at `.utility`
        let isVisible = store.activeMode == .patterns
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedPatternPresentation.build(pattern: pattern, typeclassNodes: nodes)
        }.value

        PreparedPatternPresentationCache.store(built)
        guard !Task.isCancelled, activePattern?.id == pattern.id else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            preparedPresentation = built
        }
    }
}

// MARK: - Isolated Pattern Editorial Article View

private struct PatternEditorialArticleView: View {
    let pattern: FPPatternItem
    let presentation: PreparedPatternPresentation

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.studioFontScale) private var fontScale

    @State private var canvasWidth: CGFloat = 820

    private var isWideCanvas: Bool {
        canvasWidth >= 720
    }

    private var horizontalPadding: CGFloat {
        if canvasWidth >= 920 { return 40 }
        if isWideCanvas { return 28 }
        return 20
    }

    /// Automatically chooses side-by-side vs stacked code plates using BOTH measured viewport width
    /// AND the pattern's longest display-column line at the current `studioFontScale`, guaranteeing
    /// zero right-edge line clipping even at `.large` font scale!
    private var isSideBySideCode: Bool {
        guard canvasWidth >= 980 else { return false }
        let containerWidth = min(canvasWidth, 1080) - horizontalPadding * 2
        let halfPlateWidth = (containerWidth - 20) * 0.5
        let sideBySideCodeSize = fontScale.scaledCodePoints(12.5)
        let requiredPlateWidth = CGFloat(presentation.maxPatternCodeColumns) * (sideBySideCodeSize * 0.60) + 60
        return halfPlateWidth >= requiredPlateWidth
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                detailHeader
                codeContrastSection
                problemSolutionSection
                takeawaysSection
                crossLinksSection
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 32)
            .frame(maxWidth: isSideBySideCode ? 1080 : EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.size.width / 8).rounded() * 8
        } action: { quantizedWidth in
            guard quantizedWidth > 0, canvasWidth != quantizedWidth else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                canvasWidth = quantizedWidth
            }
        }
    }

    // MARK: Expressive Asymmetric Editorial Opener

    private var monographNumeralGradient: LinearGradient {
        LinearGradient(
            colors: [palette.monographNumeralTop, palette.monographNumeralBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isWideCanvas {
                HStack(alignment: .top, spacing: 24) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(72, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.top, -8)

                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: palette.isHighContrast ? 1.25 : 0.75)
                        .padding(.vertical, 4)
                        .accessibilityHidden(true)

                    titleColumn
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(54, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)

                    titleColumn
                }
            }

            HairlineDivider(structural: true)

            if !pattern.summary.isEmpty {
                EditorialInlineText(
                    pattern.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                .textSelection(.enabled)
            }
        }
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Calm monochrome architectural metadata strip — reserves Rose/Sage/Indigo strictly for contrast plates & solution analysis
            HStack(spacing: 8) {
                Text(pattern.category)
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )

                HStack(spacing: 5) {
                    Circle()
                        .fill(palette.mutedInk)
                        .frame(width: 5, height: 5)
                        .accessibilityHidden(true)

                    Text(pattern.difficulty)
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(palette.folio, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )
            }

            EditorialInlineText(
                pattern.title,
                font: EditorialFonts.displayTitle,
                color: palette.ink,
                codePointSize: 26,
                lineSpacing: 4,
                showCodeBackground: false
            )
            .textSelection(.enabled)

            if !pattern.enTitle.isEmpty {
                Text(pattern.enTitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .italic()
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Width-Adaptive Anti-Pattern vs Idiomatic Contrast Plates

    private var codeContrastSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(title: "反模式 vs 地道写法")

            if isSideBySideCode {
                HStack(alignment: .top, spacing: 20) {
                    PatternContrastPlate(
                        title: "反模式",
                        code: pattern.antiPatternCode,
                        prepared: presentation.antiPattern,
                        isAntiPattern: true,
                        isSideBySide: true,
                        palette: palette,
                        fontScale: fontScale
                    )
                    .equatable()
                    .frame(maxWidth: .infinity)

                    PatternContrastPlate(
                        title: "地道写法",
                        code: pattern.idiomaticCode,
                        prepared: presentation.idiomatic,
                        isAntiPattern: false,
                        isSideBySide: true,
                        palette: palette,
                        fontScale: fontScale
                    )
                    .equatable()
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    PatternContrastPlate(
                        title: "反模式",
                        code: pattern.antiPatternCode,
                        prepared: presentation.antiPattern,
                        isAntiPattern: true,
                        isSideBySide: false,
                        palette: palette,
                        fontScale: fontScale
                    )
                    .equatable()

                    PatternContrastPlate(
                        title: "地道写法",
                        code: pattern.idiomaticCode,
                        prepared: presentation.idiomatic,
                        isAntiPattern: false,
                        isSideBySide: false,
                        palette: palette,
                        fontScale: fontScale
                    )
                    .equatable()
                }
            }
        }
    }

    // MARK: Sculpted Tonal Problem & Solution Diptych Panes

    @ViewBuilder
    private var problemSolutionSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(title: "问题与解法")

            if isWideCanvas {
                HStack(alignment: .top, spacing: 18) {
                    sculptedAnalysisPane(
                        title: "工程痛点",
                        systemImage: "exclamationmark.triangle.fill",
                        body: pattern.problemStatement,
                        accent: palette.vermilion,
                        surface: palette.antiPatternSurface,
                        border: palette.antiPatternBorder
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    sculptedAnalysisPane(
                        title: "解法原理",
                        systemImage: "sparkles",
                        body: pattern.solutionExplanation,
                        accent: palette.accent,
                        surface: palette.solutionPaneSurface,
                        border: palette.solutionPaneBorder
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    sculptedAnalysisPane(
                        title: "工程痛点",
                        systemImage: "exclamationmark.triangle.fill",
                        body: pattern.problemStatement,
                        accent: palette.vermilion,
                        surface: palette.antiPatternSurface,
                        border: palette.antiPatternBorder
                    )

                    sculptedAnalysisPane(
                        title: "解法原理",
                        systemImage: "sparkles",
                        body: pattern.solutionExplanation,
                        accent: palette.accent,
                        surface: palette.solutionPaneSurface,
                        border: palette.solutionPaneBorder
                    )
                }
            }
        }
    }

    private func sculptedAnalysisPane(
        title: String,
        systemImage: String,
        body: String,
        accent: Color,
        surface: Color,
        border: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            EditorialInlineText(
                body,
                font: EditorialFonts.bodyProse,
                color: palette.ink.opacity(palette.isDark ? 0.90 : 0.88),
                codePointSize: 14.5,
                lineSpacing: 7.5
            )
            .textSelection(.enabled)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 2.5)
        .background(surface)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.isDark ? palette.plateTopRim : border, border],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
    }

    // MARK: Sculpted Hairline-Ruled Key Takeaways

    private var takeawaysSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(title: "核心要点")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(pattern.keyTakeaways.enumerated()), id: \.offset) { index, takeaway in
                    HStack(alignment: .top, spacing: 15) {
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

                        EditorialInlineText(
                            takeaway,
                            font: EditorialFonts.bodyProse,
                            color: palette.ink,
                            codePointSize: 14.5,
                            lineSpacing: 7.5
                        )
                        .textSelection(.enabled)
                        .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)

                    if index < pattern.keyTakeaways.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 20)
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

    // MARK: Subtle Cross-Links to Chapters & Typeclasses

    @ViewBuilder
    private var crossLinksSection: some View {
        let relatedTypeclasses = presentation.relatedTypeclasses
        if !pattern.relatedChapterIds.isEmpty || !relatedTypeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "延伸精读")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(pattern.relatedChapterIds, id: \.self) { chapterId in
                            let title = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            Button {
                                StudioHaptics.tap()
                                store.jumpToChapter(chapterId)
                            } label: {
                                Label("Ch.\(String(format: "%02d", chapterId)) · \(title)", systemImage: "book.closed")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                        }

                        ForEach(relatedTypeclasses) { node in
                            Button {
                                StudioHaptics.tap()
                                store.jumpToTypeclass(node.id)
                            } label: {
                                Label(node.id, systemImage: "point.3.connected.trianglepath.dotted")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Sculpted Architectural Contrast Code Plate (Zero Copy-Button Clutter, Equatable, Zero Offscreen Shadow)

private struct PatternContrastPlate: View, Equatable {
    let title: String
    let code: String
    let prepared: PreparedPatternCodeBlock
    let isAntiPattern: Bool
    let isSideBySide: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    private var lineCount: Int { prepared.lineCount }
    private var lineNumberText: String { prepared.lineNumberText }
    private var highlightedCode: AttributedString { prepared.highlightedCode }

    private var plateCodeFont: Font {
        EditorialFonts.scaledCode(isSideBySide ? 12.5 : 13.0, weight: .regular, scale: fontScale)
    }

    private var plateLineSpacing: CGFloat {
        4.5 * fontScale.codeScaleMultiplier
    }

    var body: some View {
        let accentColor = isAntiPattern ? palette.vermilion : palette.jade
        let headerBackground = isAntiPattern ? palette.antiPatternHeader : palette.idiomaticHeader
        let borderColor = isAntiPattern ? palette.antiPatternBorder : palette.idiomaticBorder
        let shouldShowGutter = lineCount >= 2

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(accentColor)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(isAntiPattern ? "ANTI-PATTERN" : "IDIOMATIC")
                    .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale))
                    .tracking(0.8)
                    .foregroundStyle(palette.codeMuted)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10.5)
            .background(headerBackground)

            HairlineDivider(color: borderColor)

            HStack(alignment: .top, spacing: 0) {
                if shouldShowGutter {
                    Text(lineNumberText)
                        .font(plateCodeFont.monospacedDigit())
                        .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                        .lineSpacing(plateLineSpacing)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, 11)
                        .padding(.trailing, 8)
                        .padding(.vertical, 14)
                        .frame(maxHeight: .infinity, alignment: .topTrailing)
                        .background(palette.codeGutterBackground)
                        .accessibilityHidden(true)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)
                        .accessibilityHidden(true)
                }

                ScrollView(.horizontal, showsIndicators: true) {
                    Text(highlightedCode)
                        .font(plateCodeFont)
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(plateLineSpacing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, shouldShowGutter ? 12 : 14)
                        .padding(.trailing, 14)
                        .padding(.vertical, 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(palette.codeWell)
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            // Full-height 2.5pt vertical left rail matching CodePlateView across Reader & Hackage (zero corner slivers)
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.isDark ? palette.plateTopRim : borderColor, borderColor],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .draggable(code)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title)代码示例")
    }
}


// MARK: - Isolated Sidebar Search Leaf (Zero Patterns Body Re-Evaluation on Tab Switch)

private struct PatternsSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜索模式、反模式或关键词",
            accessibilityIdentifier: "patterns_sidebar_search",
            isActiveWorkspace: store.activeMode == .patterns
        )
    }
}
