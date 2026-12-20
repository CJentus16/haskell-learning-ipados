import SwiftUI
import UIKit

// MARK: - Patterns Cheatsheet View

public struct PatternsCheatsheetView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var selectedPatternId: String? = nil
    @State private var selectedCategory: String = "ALL"
    @State private var copiedBlockId: String? = nil

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private var categories: [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for item in allPatterns {
            if !seen.contains(item.category) {
                seen.insert(item.category)
                ordered.append(item.category)
            }
        }
        return ordered
    }

    private var filteredPatterns: [FPPatternItem] {
        if selectedCategory == "ALL" {
            return allPatterns
        }
        return allPatterns.filter { $0.category == selectedCategory }
    }

    private var activePattern: FPPatternItem? {
        if let selectedPatternId,
           let matched = filteredPatterns.first(where: { $0.id == selectedPatternId }) {
            return matched
        }
        if let selectedPatternId,
           let anyMatched = allPatterns.first(where: { $0.id == selectedPatternId }) {
            return anyMatched
        }
        return filteredPatterns.first ?? allPatterns.first
    }

    public var body: some View {
        Group {
            if allPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在载入实战模式手册…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if horizontalSizeClass == .regular {
                regularMasterDetailLayout
            } else {
                compactSelectorDetailLayout
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            if selectedPatternId == nil {
                selectedPatternId = allPatterns.first?.id
            }
        }
        .onChange(of: allPatterns.count) { _, _ in
            if selectedPatternId == nil {
                selectedPatternId = allPatterns.first?.id
            }
        }
    }

    // MARK: - Regular Width (Master 300pt + Editorial Detail)

    private var regularMasterDetailLayout: some View {
        HStack(spacing: 0) {
            masterListPane
                .frame(width: 300)
                .background(palette.folio)

            Rectangle()
                .fill(palette.hairline)
                .frame(width: palette.isHighContrast ? 1.5 : 1)
                .accessibilityHidden(true)

            if let pattern = activePattern {
                patternDetailScrollView(pattern)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var masterListPane: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FP 实战模式")
                            .font(EditorialFonts.subheading)
                            .foregroundStyle(palette.ink)
                        Text("Production Haskell Idioms")
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.mutedInk)
                    }
                    Spacer()
                    EditorialBadge("\(allPatterns.count) 篇", tone: .accent)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        categoryChip(title: "全部", isSelected: selectedCategory == "ALL") {
                            selectedCategory = "ALL"
                        }
                        ForEach(categories, id: \.self) { category in
                            categoryChip(title: category, isSelected: selectedCategory == category) {
                                selectedCategory = category
                                if let first = filteredPatterns.first {
                                    selectedPatternId = first.id
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)

            HairlineDivider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredPatterns) { pattern in
                        masterListRow(pattern)
                        HairlineDivider()
                            .padding(.leading, 14)
                    }
                }
                .padding(.bottom, 20)
            }
        }
    }

    private func masterListRow(_ pattern: FPPatternItem) -> some View {
        let isSelected = activePattern?.id == pattern.id

        return Button {
            selectedPatternId = pattern.id
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(pattern.num)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                    .frame(width: 24, alignment: .leading)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 5) {
                    Text(pattern.title)
                        .font(EditorialFonts.captionProse)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: isSelected ? .semibold : .medium, bold: .bold))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)

                    Text(pattern.enTitle)
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        EditorialBadge(pattern.category, tone: isSelected ? .accent : .neutral)
                        EditorialBadge(pattern.difficulty, tone: difficultyTone(pattern.difficulty))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? palette.accentTint : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("模式 \(pattern.num)，\(pattern.title)，\(pattern.category)，难度\(pattern.difficulty)")
    }

    // MARK: - Compact Width (Selector Chips + Detail)

    private var compactSelectorDetailLayout: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("FP 实战模式 · \(allPatterns.count) 篇")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)
                    Spacer()
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(allPatterns) { pattern in
                            let isSelected = activePattern?.id == pattern.id
                            Button {
                                selectedPatternId = pattern.id
                            } label: {
                                HStack(spacing: 6) {
                                    Text(pattern.num)
                                        .font(EditorialFonts.monoBadge)
                                        .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.accent)
                                    Text(pattern.title)
                                        .font(EditorialFonts.captionProse)
                                        .lineLimit(1)
                                        .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.ink)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? palette.accent : palette.canvas)
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(palette.folio)

            HairlineDivider()

            if let pattern = activePattern {
                patternDetailScrollView(pattern)
            }
        }
    }

    // MARK: - Editorial Pattern Detail

    private func patternDetailScrollView(_ pattern: FPPatternItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                detailHeader(pattern)
                problemAndSolutionCards(pattern)
                codeContrastSection(pattern)
                ghciDemoSection(pattern)
                takeawaysSection(pattern)
                relatedChaptersSection(pattern)
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .id(pattern.id)
    }

    private func detailHeader(_ pattern: FPPatternItem) -> some View {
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

            Text(pattern.enTitle)
                .font(EditorialFonts.subheading)
                .italic()
                .foregroundStyle(palette.secondaryInk)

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

            HairlineDivider(structural: true)
        }
    }

    @ViewBuilder
    private func problemAndSolutionCards(_ pattern: FPPatternItem) -> some View {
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

    private func codeContrastSection(_ pattern: FPPatternItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "ANTI-PATTERN VS IDIOMATIC HASKELL",
                title: "反模式 vs 地道 Haskell 对比",
                subtitle: "左/上侧展示脆弱或高成本的常见写法，右/下侧展示类型安全且可组合的地道实现。"
            )

            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: 14) {
                    contrastCodePlate(
                        id: "\(pattern.id)-anti",
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    contrastCodePlate(
                        id: "\(pattern.id)-idiomatic",
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    contrastCodePlate(
                        id: "\(pattern.id)-anti",
                        title: "反模式 · Anti-Pattern",
                        code: pattern.antiPatternCode,
                        isAntiPattern: true
                    )
                    contrastCodePlate(
                        id: "\(pattern.id)-idiomatic",
                        title: "地道 Haskell · Idiomatic",
                        code: pattern.idiomaticCode,
                        isAntiPattern: false
                    )
                }
            }
        }
    }

    private func contrastCodePlate(
        id: String,
        title: String,
        code: String,
        isAntiPattern: Bool
    ) -> some View {
        let accentColor = isAntiPattern ? palette.fault : palette.verified
        let tintColor = isAntiPattern ? palette.faultTint : palette.verifiedTint
        let isCopied = copiedBlockId == id

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label(title, systemImage: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(accentColor)

                Spacer(minLength: 6)

                Button {
                    copyCode(code, blockId: id)
                } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(isCopied ? palette.verified : palette.secondaryInk)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制\(title)代码")

                if !isAntiPattern {
                    Button {
                        store.openInGhci(code: code, command: .eval, autoRun: true)
                    } label: {
                        Label("试运行", systemImage: "play.fill")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("在 GHCi 中试运行地道写法")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(tintColor)

            HairlineDivider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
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

    private func ghciDemoSection(_ pattern: FPPatternItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "GHCI VERIFICATION",
                title: "GHCi 交互演示"
            )

            CodePlateView(
                title: "\(pattern.title) · 可运行演示",
                code: pattern.ghciDemo,
                onRunInGhci: { code in
                    store.openInGhci(code: code, command: .eval, autoRun: true)
                },
                onCheckType: { code in
                    store.openInGhci(code: code, command: .type, autoRun: true)
                }
            )
        }
    }

    private func takeawaysSection(_ pattern: FPPatternItem) -> some View {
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

    private func relatedChaptersSection(_ pattern: FPPatternItem) -> some View {
        Group {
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
    }

    // MARK: - Helpers

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.secondaryInk)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isSelected ? palette.accent : palette.canvas)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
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

    private func copyCode(_ code: String, blockId: String) {
        UIPasteboard.general.string = code
        copiedBlockId = blockId
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if copiedBlockId == blockId {
                    copiedBlockId = nil
                }
            }
        }
    }
}
