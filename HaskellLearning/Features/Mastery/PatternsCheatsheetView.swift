import SwiftUI
import UIKit

// MARK: - Grouped Pattern Section Model

private struct PatternCategoryGroup: Identifiable, Hashable {
    let category: String
    let items: [FPPatternItem]

    var id: String { category }
}

// MARK: - Patterns Sidebar View (Unified Native iPadOS Sidebar)

public struct PatternsSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var groupedSections: [PatternCategoryGroup] = []
    @State private var filteredCount: Int = 0

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private var activePatternId: String? {
        store.selectedPatternId ?? groupedSections.first?.items.first?.id ?? allPatterns.first?.id
    }

    private var categoryOptions: [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部", count: allPatterns.count)
        ]
        for category in repository.fpPatternCategories {
            options.append(StudioSidebarFilterOption(id: category, title: category))
        }
        return options
    }

    private var filterTaskKey: String {
        "\(selectedCategory)|\(searchText)|\(allPatterns.count)"
    }

    public var body: some View {
        List {
            Section {
                StudioSidebarHeader(
                    subtitle: "生产级纯函数式范式 · \(filteredCount) / \(allPatterns.count) 篇",
                    controls: {
                        StudioSidebarFilterStrip(
                            options: categoryOptions,
                            selection: $selectedCategory
                        )
                    }
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 6, trailing: 10))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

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
                        ForEach(group.items) { pattern in
                            let isSelected = activePatternId == pattern.id
                            StudioSidebarRow(
                                title: pattern.title,
                                subtitle: conciseSubtitle(for: pattern),
                                isSelected: isSelected,
                                action: {
                                    store.selectedPatternId = pattern.id
                                },
                                leading: {
                                    StudioSidebarIndexBadge(
                                        pattern.num,
                                        isSelected: isSelected
                                    )
                                }
                            )
                            .accessibilityLabel("模式 \(pattern.num)，\(pattern.title)，\(pattern.category)，难度\(pattern.difficulty)")
                        }
                    } header: {
                        StudioSidebarSectionHeader(group.category, countText: "\(group.items.count)")
                    }
                }
            }
        }
        .studioSidebarStyle(title: "实战模式")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索模式、反模式或关键词"
        )
        .onAppear {
            rebuildGroups(autoSelectIfMissing: store.selectedPatternId == nil)
        }
        .task(id: filterTaskKey) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildGroups(autoSelectIfMissing: true)
        }
    }

    private func conciseSubtitle(for pattern: FPPatternItem) -> String {
        if pattern.enTitle.isEmpty {
            return pattern.difficulty
        }
        return "\(pattern.enTitle) · \(pattern.difficulty)"
    }

    private func rebuildGroups(autoSelectIfMissing: Bool) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = allPatterns.filter { item in
            if selectedCategory != "ALL" && item.category != selectedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            if item.title.lowercased().contains(query) { return true }
            if item.enTitle.lowercased().contains(query) { return true }
            if item.category.lowercased().contains(query) { return true }
            if item.summary.lowercased().contains(query) { return true }
            if item.num.lowercased().contains(query) { return true }
            return item.keyTakeaways.contains { $0.lowercased().contains(query) }
        }

        var order: [String] = []
        var buckets: [String: [FPPatternItem]] = [:]
        for item in matched {
            if buckets[item.category] == nil {
                order.append(item.category)
                buckets[item.category] = []
            }
            buckets[item.category, default: []].append(item)
        }

        groupedSections = order.map { cat in
            PatternCategoryGroup(category: cat, items: buckets[cat] ?? [])
        }
        filteredCount = matched.count

        if autoSelectIfMissing {
            if let current = store.selectedPatternId, matched.contains(where: { $0.id == current }) {
                return
            }
            if let first = matched.first {
                store.selectedPatternId = first.id
            }
        }
    }
}

// MARK: - Patterns Detail View (Spacious Side-by-Side Editorial Contrast)

public struct PatternsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var copiedIdiomatic: Bool = false

    public init() {}

    private var activePattern: FPPatternItem? {
        if let id = store.selectedPatternId,
           let direct = repository.fpPattern(id: id) {
            return direct
        }
        return repository.fpPatterns.first
    }

    public var body: some View {
        Group {
            if repository.fpPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入实战模式手册…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let pattern = activePattern {
                PatternEditorialArticleView(pattern: pattern)
                    .id(pattern.id)
            } else {
                ContentUnavailableView {
                    Label("未选择实战模式", systemImage: "square.stack.3d.up")
                } description: {
                    Text("从左侧目录选择任意模式以查看反模式对比与工程权衡。")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let pattern = activePattern, !pattern.idiomaticCode.isEmpty {
                    Button {
                        copyIdiomatic(pattern.idiomaticCode)
                    } label: {
                        Label(
                            copiedIdiomatic ? "已复制范式" : "复制地道实现",
                            systemImage: copiedIdiomatic ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .accessibilityLabel("复制地道 Haskell 实现代码")
                }
            }
        }
    }

    private func copyIdiomatic(_ code: String) {
        UIPasteboard.general.string = code
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            copiedIdiomatic = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    copiedIdiomatic = false
                }
            }
        }
    }
}

// MARK: - Isolated Pattern Editorial Article View

private struct PatternEditorialArticleView: View {
    let pattern: FPPatternItem

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var relatedTypeclasses: [TypeclassNode] = []
    @State private var isWideCanvas: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                detailHeader
                codeContrastSection
                tradeOffSection
                takeawaysSection
                crossLinksSection
            }
            .padding(.horizontal, isWideCanvas ? 40 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width >= 720
        } action: { wide in
            isWideCanvas = wide
        }
        .task(id: pattern.id) {
            relatedTypeclasses = resolveRelatedTypeclasses()
        }
    }

    // MARK: Editorial Header

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("PATTERN \(pattern.num)")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)
                    .tracking(0.6)

                Text("·")
                    .foregroundStyle(palette.mutedInk)

                Text(pattern.category)
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.secondaryInk)

                Text("·")
                    .foregroundStyle(palette.mutedInk)

                Text(pattern.difficulty)
                    .font(EditorialFonts.footnote)
                    .fontWeight(.medium)
                    .foregroundStyle(difficultyColor(pattern.difficulty))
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
                    .font(EditorialFonts.subheading)
                    .italic()
                    .foregroundStyle(palette.secondaryInk)
            }

            if !pattern.summary.isEmpty {
                EditorialInlineText(
                    pattern.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink.opacity(0.92),
                    codePointSize: 16,
                    lineSpacing: 7
                )
                .textSelection(.enabled)
                .padding(.top, 4)
            }

            HairlineDivider(structural: true)
                .padding(.top, 6)
        }
    }

    // MARK: Side-by-Side Anti-Pattern vs Idiomatic Haskell

    private var codeContrastSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "ANTI-PATTERN VS IDIOMATIC HASKELL",
                title: "反模式 vs 地道 Haskell 对照",
                subtitle: isWideCanvas
                    ? "左侧展示脆弱或高心智负担的常见写法，右侧展示类型安全且可组合的纯函数式范式。"
                    : "上方展示脆弱或高心智负担的常见写法，下方展示类型安全且可组合的纯函数式范式。"
            )

            if isWideCanvas {
                HStack(alignment: .top, spacing: 18) {
                    PatternContrastPlate(
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    .frame(maxWidth: .infinity)

                    PatternContrastPlate(
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    PatternContrastPlate(
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    PatternContrastPlate(
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                }
            }
        }
    }

    // MARK: Real-World Trade-Offs (Problem vs Solution)

    @ViewBuilder
    private var tradeOffSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "ENGINEERING TRADE-OFFS",
                title: "工程痛点与解法原理"
            )

            if isWideCanvas {
                HStack(alignment: .top, spacing: 18) {
                    tradeOffPane(
                        eyebrow: "PROBLEM STATEMENT",
                        title: "工程痛点",
                        body: pattern.problemStatement,
                        accentBar: palette.warn
                    )
                    .frame(maxWidth: .infinity)

                    tradeOffPane(
                        eyebrow: "FUNCTIONAL SOLUTION",
                        title: "Haskell 解法原理",
                        body: pattern.solutionExplanation,
                        accentBar: palette.accent
                    )
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    tradeOffPane(
                        eyebrow: "PROBLEM STATEMENT",
                        title: "工程痛点",
                        body: pattern.problemStatement,
                        accentBar: palette.warn
                    )
                    tradeOffPane(
                        eyebrow: "FUNCTIONAL SOLUTION",
                        title: "Haskell 解法原理",
                        body: pattern.solutionExplanation,
                        accentBar: palette.accent
                    )
                }
            }
        }
    }

    private func tradeOffPane(eyebrow: String, title: String, body: String, accentBar: Color) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentBar)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 8) {
                Text(eyebrow)
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(accentBar)
                    .tracking(0.5)

                Text(title)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)

                EditorialInlineText(
                    body,
                    font: EditorialFonts.bodyProse,
                    color: palette.secondaryInk,
                    codePointSize: 14.5,
                    lineSpacing: 6
                )
                .textSelection(.enabled)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
    }

    // MARK: Key Takeaways (Clean Editorial Numbered List)

    private var takeawaysSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "KEY TAKEAWAYS",
                title: "核心工程要点"
            )

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(pattern.keyTakeaways.enumerated()), id: \.offset) { index, takeaway in
                    HStack(alignment: .top, spacing: 14) {
                        Text(String(format: "%02d", index + 1))
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                            .frame(width: 24, alignment: .leading)
                            .padding(.top, 3)

                        EditorialInlineText(
                            takeaway,
                            font: EditorialFonts.bodyProse,
                            color: palette.ink.opacity(0.92),
                            codePointSize: 14.5,
                            lineSpacing: 6
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 12)

                    if index < pattern.keyTakeaways.count - 1 {
                        HairlineDivider()
                    }
                }
            }
        }
    }

    // MARK: Subtle Cross-Links to Chapters & Typeclasses

    @ViewBuilder
    private var crossLinksSection: some View {
        if !pattern.relatedChapterIds.isEmpty || !relatedTypeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(
                    eyebrow: "FURTHER EXPLORATION",
                    title: "延伸精读与类型类"
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(pattern.relatedChapterIds, id: \.self) { chapterId in
                            let title = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            Button {
                                store.jumpToChapter(chapterId)
                            } label: {
                                Label("Ch.\(String(format: "%02d", chapterId)) · \(title)", systemImage: "book.closed")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                        }

                        ForEach(relatedTypeclasses) { node in
                            Button {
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

    private func resolveRelatedTypeclasses() -> [TypeclassNode] {
        let nodes = repository.typeclassGraph.nodes
        guard !nodes.isEmpty else { return [] }
        let searchable = "\(pattern.title) \(pattern.enTitle) \(pattern.summary) \(pattern.solutionExplanation) \(pattern.idiomaticCode)"
        var matched: [TypeclassNode] = []
        var seen: Set<String> = []
        for node in nodes {
            if searchable.contains(node.id), seen.insert(node.id).inserted {
                matched.append(node)
                if matched.count >= 4 { break }
            }
        }
        return matched
    }

    private func difficultyColor(_ difficulty: String) -> Color {
        if difficulty.contains("核心") || difficulty.contains("难") {
            return palette.fault
        }
        if difficulty.contains("进阶") {
            return palette.warn
        }
        return palette.verified
    }
}

// MARK: - Isolated Subview: Adaptive Contrast Code Plate

private struct PatternContrastPlate: View {
    let title: String
    let code: String
    let isAntiPattern: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didCopy: Bool = false

    var body: some View {
        let accentColor = isAntiPattern ? palette.fault : palette.verified
        let headerTint = isAntiPattern ? palette.faultTint : palette.verifiedTint
        let highlighted = HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label(title, systemImage: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(accentColor)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Button {
                    copyCode()
                } label: {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(didCopy ? palette.verified : palette.codeMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(didCopy ? palette.verifiedTint : palette.canvas.opacity(palette.isDark ? 0.35 : 0.7))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制\(title)代码")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(headerTint)

            HairlineDivider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell)
        }
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }

    private func copyCode() {
        UIPasteboard.general.string = code
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            didCopy = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        }
    }
}
