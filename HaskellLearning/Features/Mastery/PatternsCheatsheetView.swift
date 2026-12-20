import SwiftUI
import UIKit

// MARK: - Patterns Cheatsheet View

public struct PatternsCheatsheetView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedPatternId: String? = nil
    @State private var selectedCategory: String = "ALL"
    @State private var searchText: String = ""
    @State private var filteredPatterns: [FPPatternItem] = []
    @State private var isCompactCatalogPresented: Bool = false

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private var activePattern: FPPatternItem? {
        if let selectedPatternId,
           let matched = filteredPatterns.first(where: { $0.id == selectedPatternId }) {
            return matched
        }
        if let selectedPatternId,
           let direct = repository.fpPattern(id: selectedPatternId) {
            return direct
        }
        return filteredPatterns.first ?? allPatterns.first
    }

    private var categoryOptions: [EditorialCatalogFilterOption] {
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: "ALL", title: "全部", count: allPatterns.count)
        ]
        for category in repository.fpPatternCategories {
            options.append(EditorialCatalogFilterOption(id: category, title: category))
        }
        return options
    }

    private var filterSignature: String {
        "\(selectedCategory)|\(searchText)|\(allPatterns.count)"
    }

    public var body: some View {
        Group {
            if allPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入实战模式手册…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
            } else {
                EditorialCatalogLayout(
                    compactTitle: "实战模式目录",
                    compactSelectionTitle: activePattern.map { "\($0.num) · \($0.title)" },
                    isCompactCatalogPresented: $isCompactCatalogPresented
                ) {
                    catalogSidebar
                } detail: {
                    if let pattern = activePattern {
                        PatternDetailScrollView(pattern: pattern)
                            .id(pattern.id)
                    } else {
                        EditorialEmptyCatalogState(
                            systemImage: "square.stack.3d.up",
                            title: "未选择实战模式",
                            message: "从左侧目录选择任意模式以查看反模式对比与工程要点。",
                            resetLabel: "显示全部模式"
                        ) {
                            selectedCategory = "ALL"
                            searchText = ""
                        }
                    }
                }
            }
        }
        .onAppear {
            if let linked = store.selectedPatternId {
                selectedPatternId = linked
            } else if selectedPatternId == nil {
                selectedPatternId = allPatterns.first?.id
            }
            rebuildFilteredPatterns(autoSelectIfMissing: true)
        }
        .onChange(of: store.selectedPatternId) { _, incoming in
            if let incoming, incoming != selectedPatternId {
                selectedPatternId = incoming
            }
        }
        .task(id: filterSignature) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildFilteredPatterns(autoSelectIfMissing: true)
        }
    }

    // MARK: - Unified Catalog Sidebar

    private var catalogSidebar: some View {
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "PRODUCTION IDIOMS",
                title: "FP 实战模式",
                subtitle: "生产级纯函数式架构与反模式对照"
            ) {
                EditorialBadge("\(allPatterns.count) 篇", tone: .accent)
            } controls: {
                VStack(spacing: 8) {
                    EditorialCatalogSearchBar(
                        text: $searchText,
                        placeholder: "搜索模式、反模式或关键词…"
                    )

                    EditorialCatalogFilterStrip(
                        options: categoryOptions,
                        selection: $selectedCategory
                    )
                }
            }

            HairlineDivider()

            if filteredPatterns.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "square.stack.3d.up",
                    title: "未找到匹配模式",
                    message: "尝试清空搜索词或切换全部分类。",
                    resetLabel: "重置筛选"
                ) {
                    searchText = ""
                    selectedCategory = "ALL"
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        EditorialCatalogSectionHeader(
                            selectedCategory == "ALL" ? "全部实战模式" : selectedCategory,
                            countText: "\(filteredPatterns.count) 篇"
                        )

                        ForEach(filteredPatterns) { pattern in
                            let isSelected = activePattern?.id == pattern.id
                            EditorialCatalogRow(
                                title: pattern.title,
                                subtitle: pattern.enTitle.isEmpty ? pattern.summary : pattern.enTitle,
                                tags: [pattern.category, pattern.difficulty],
                                isSelected: isSelected,
                                action: {
                                    selectedPatternId = pattern.id
                                    store.selectedPatternId = pattern.id
                                    isCompactCatalogPresented = false
                                },
                                leading: {
                                    EditorialCatalogIndexBadge(
                                        pattern.num,
                                        isSelected: isSelected
                                    )
                                }
                            )
                            .accessibilityLabel("模式 \(pattern.num)，\(pattern.title)，\(pattern.category)，难度\(pattern.difficulty)")
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(palette.folio)
    }

    // MARK: - Filtering

    private func rebuildFilteredPatterns(autoSelectIfMissing: Bool) {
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
        filteredPatterns = matched
        if autoSelectIfMissing {
            if let current = selectedPatternId, matched.contains(where: { $0.id == current }) {
                return
            }
            if let first = matched.first {
                selectedPatternId = first.id
            }
        }
    }
}

// MARK: - Isolated Pattern Detail Scroll View

private struct PatternDetailScrollView: View {
    let pattern: FPPatternItem

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                detailHeader
                problemAndSolutionCards
                codeContrastSection
                takeawaysSection
                relatedChaptersSection
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                EditorialBadge("PATTERN \(pattern.num)", tone: .accent)
                EditorialBadge(pattern.category, tone: .neutral)
                EditorialBadge(pattern.difficulty, tone: difficultyTone(pattern.difficulty))
            }

            Text(pattern.title)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
                .textSelection(.enabled)

            if !pattern.enTitle.isEmpty {
                Text(pattern.enTitle)
                    .font(EditorialFonts.subheading)
                    .italic()
                    .foregroundStyle(palette.secondaryInk)
            }

            if !pattern.summary.isEmpty {
                Text(pattern.summary)
                    .font(EditorialFonts.leadProse)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
            }

            HairlineDivider(structural: true)
        }
    }

    @ViewBuilder
    private var problemAndSolutionCards: some View {
        if horizontalSizeClass == .regular {
            HStack(alignment: .top, spacing: 16) {
                narrativeCard(
                    eyebrow: "PROBLEM STATEMENT",
                    title: "工程痛点",
                    body: pattern.problemStatement,
                    accentBar: palette.warn
                )
                narrativeCard(
                    eyebrow: "FUNCTIONAL SOLUTION",
                    title: "Haskell 解法原理",
                    body: pattern.solutionExplanation,
                    accentBar: palette.accent
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                narrativeCard(
                    eyebrow: "PROBLEM STATEMENT",
                    title: "工程痛点",
                    body: pattern.problemStatement,
                    accentBar: palette.warn
                )
                narrativeCard(
                    eyebrow: "FUNCTIONAL SOLUTION",
                    title: "Haskell 解法原理",
                    body: pattern.solutionExplanation,
                    accentBar: palette.accent
                )
            }
        }
    }

    private func narrativeCard(eyebrow: String, title: String, body: String, accentBar: Color) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentBar)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 8) {
                Text(eyebrow)
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(accentBar)
                Text(title)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)
                Text(body)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5)
                    .textSelection(.enabled)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private var codeContrastSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "ANTI-PATTERN VS IDIOMATIC HASKELL",
                title: "反模式 vs 地道 Haskell 对比",
                subtitle: "左/上侧展示脆弱或高成本的常见写法，右/下侧展示类型安全且可组合的地道实现。"
            )

            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: 14) {
                    PatternContrastCodePlate(
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    PatternContrastCodePlate(
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    PatternContrastCodePlate(
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    PatternContrastCodePlate(
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                }
            }
        }
    }

    private var takeawaysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "KEY TAKEAWAYS",
                title: "核心要点清单"
            )

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(pattern.keyTakeaways.enumerated()), id: \.offset) { index, takeaway in
                    HStack(alignment: .top, spacing: 10) {
                        Text(String(format: "%02d", index + 1))
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                            .padding(.top, 2)

                        Text(takeaway)
                            .font(EditorialFonts.bodyProse)
                            .foregroundStyle(palette.ink)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(palette.folio, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var relatedChaptersSection: some View {
        if !pattern.relatedChapterIds.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                EditorialSectionHeader(
                    eyebrow: "RELATED CHAPTERS",
                    title: "延伸精读章节"
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(pattern.relatedChapterIds, id: \.self) { chapterId in
                            let title = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            Button {
                                store.jumpToChapter(chapterId)
                            } label: {
                                Label("Ch.\(String(format: "%02d", chapterId)) · \(title)", systemImage: "book.closed")
                                    .font(EditorialFonts.captionProse)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                        }
                    }
                }
            }
        }
    }

    private func difficultyTone(_ difficulty: String) -> EditorialBadgeTone {
        if difficulty.contains("核心") || difficulty.contains("难") {
            return .fault
        }
        if difficulty.contains("进阶") {
            return .warn
        }
        return .verified
    }
}

// MARK: - Isolated Subview: Pattern Contrast Code Plate

private struct PatternContrastCodePlate: View {
    let title: String
    let code: String
    let isAntiPattern: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didCopy: Bool = false

    var body: some View {
        let accentColor = isAntiPattern ? palette.fault : palette.verified
        let tintColor = isAntiPattern ? palette.faultTint : palette.verifiedTint
        let highlighted = HaskellSyntaxHighlighter.highlight(code, onDarkWell: true)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label(title, systemImage: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(accentColor)

                Spacer(minLength: 6)

                Button {
                    copyCode()
                } label: {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(didCopy ? palette.verified : palette.secondaryInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.canvas.opacity(0.65), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制\(title)代码")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(tintColor)

            HairlineDivider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell)
        }
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(accentColor.opacity(palette.isHighContrast ? 0.72 : 0.35), lineWidth: palette.isHighContrast ? 1.5 : 1)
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
