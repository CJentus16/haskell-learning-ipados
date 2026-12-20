import SwiftUI
import UIKit

// MARK: - H-99 Filter Types

private enum H99DifficultyFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case easy = "*"
    case medium = "**"
    case hard = "***"
    case open = "open"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全难度"
        case .easy: return "★ 入门"
        case .medium: return "★★ 进阶"
        case .hard: return "★★★ 挑战"
        case .open: return "开放"
        }
    }

    func matches(_ problem: H99Problem) -> Bool {
        switch self {
        case .all: return true
        case .easy: return problem.difficulty == "*"
        case .medium: return problem.difficulty == "**"
        case .hard: return problem.difficulty == "***"
        case .open: return problem.difficulty == nil || (problem.difficulty != "*" && problem.difficulty != "**" && problem.difficulty != "***")
        }
    }
}

private enum H99StatusFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case unsolved = "未完成"
    case solved = "已解决"

    var id: String { rawValue }
}

// MARK: - H-99 Arena View

public struct H99ArenaView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.openURL) private var openURL

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var difficultyFilter: H99DifficultyFilter = .all
    @State private var statusFilter: H99StatusFilter = .all

    // Compact-width navigation state (1/3 Split View & Slide Over)
    @State private var isShowingCompactWorkspace: Bool = false

    // Workspace state for active problem
    @State private var draftCode: String = ""
    @State private var isDropTargeted: Bool = false
    @State private var showApproachHint: Bool = false
    @State private var showSignatureHint: Bool = false
    @State private var showKeywordsHint: Bool = false
    @State private var selectedSolutionVariant: Int = 1

    // Inline code runner output
    @State private var isRunningDraft: Bool = false
    @State private var draftEvalResult: GhciEvalResult? = nil
    @State private var draftEvalCommand: GhciCommand = .eval

    public init() {}

    private var allProblems: [H99Problem] {
        repository.h99Dataset.problems
    }

    private var filteredProblems: [H99Problem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return allProblems.filter { problem in
            if selectedCategory != "ALL" && problem.category != selectedCategory {
                return false
            }
            if !difficultyFilter.matches(problem) {
                return false
            }
            let isSolved = store.solvedH99Ids.contains(problem.id)
            switch statusFilter {
            case .all: break
            case .solved: if !isSolved { return false }
            case .unsolved: if isSolved { return false }
            }
            if !query.isEmpty {
                let haystack = [
                    problem.id,
                    problem.displayNumber,
                    problem.title,
                    problem.zhSummary,
                    problem.categoryZh,
                    problem.hints.keywords.joined(separator: " ")
                ].joined(separator: " ").lowercased()
                if !haystack.contains(query) {
                    return false
                }
            }
            return true
        }
    }

    private var activeProblem: H99Problem? {
        if let selectedId = store.selectedH99Id,
           let matched = repository.h99Problem(id: selectedId) {
            return matched
        }
        return filteredProblems.first ?? allProblems.first
    }

    private var solvedCount: Int {
        store.solvedH99Ids.count
    }

    private var totalProblemCount: Int {
        max(allProblems.count, 1)
    }

    public var body: some View {
        Group {
            if allProblems.isEmpty {
                emptyLoadingState
            } else if horizontalSizeClass == .regular {
                regularSplitLayout
            } else {
                compactAdaptiveLayout
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            syncWorkspaceForCurrentProblem()
        }
        .onChange(of: store.selectedH99Id) { _, _ in
            syncWorkspaceForCurrentProblem()
        }
        .onChange(of: allProblems.count) { _, _ in
            syncWorkspaceForCurrentProblem()
        }
    }

    // MARK: - Adaptive Layouts

    private var regularSplitLayout: some View {
        HStack(spacing: 0) {
            problemListPane
                .frame(width: 320)
                .background(palette.folio)

            Rectangle()
                .fill(palette.hairline)
                .frame(width: palette.isHighContrast ? 1.5 : 1)
                .accessibilityHidden(true)

            if let problem = activeProblem {
                problemWorkspacePane(for: problem)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                placeholderDetailView
            }
        }
    }

    private var compactAdaptiveLayout: some View {
        Group {
            if isShowingCompactWorkspace, let problem = activeProblem {
                VStack(spacing: 0) {
                    compactWorkspaceTopBar(for: problem)
                    HairlineDivider()
                    problemWorkspacePane(for: problem)
                }
            } else {
                problemListPane
            }
        }
    }

    private func compactWorkspaceTopBar(for problem: H99Problem) -> some View {
        HStack(spacing: 10) {
            Button {
                if reduceMotion {
                    isShowingCompactWorkspace = false
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        isShowingCompactWorkspace = false
                    }
                }
            } label: {
                Label("题库列表", systemImage: "chevron.left")
                    .font(EditorialFonts.captionProse)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accent)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 36)
            .hoverEffect(.highlight)
            .accessibilityLabel("返回 H-99 题目列表")

            Spacer(minLength: 6)

            Text(problem.displayNumber)
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)

            HStack(spacing: 6) {
                Button {
                    navigateAdjacentProblem(offset: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .foregroundStyle(palette.ink)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("上一题")

                Button {
                    navigateAdjacentProblem(offset: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .foregroundStyle(palette.ink)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("下一题")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.folio)
    }

    // MARK: - Left Pane: Problem List & Filters

    private var problemListPane: some View {
        VStack(spacing: 0) {
            // Header + Progress
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("H-99 实战题库")
                            .font(EditorialFonts.subheading)
                            .foregroundStyle(palette.ink)
                        Text("Ninety-Nine Haskell Problems")
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.mutedInk)
                    }
                    Spacer()
                    EditorialBadge("\(solvedCount) / \(allProblems.count)", tone: solvedCount > 0 ? .verified : .neutral)
                }

                // Subtle Sage progress rail
                GeometryReader { geo in
                    let ratio = min(1.0, max(0.0, CGFloat(solvedCount) / CGFloat(totalProblemCount)))
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.verified)
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 5)
                .accessibilityLabel("已完成 \(solvedCount) 道，共 \(allProblems.count) 道题")

                // Search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    TextField("搜索题号、标题或关键词…", text: $searchText)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.ink)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清除搜索")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 1)
                )

                // Category horizontal pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterPill(
                            title: "全部 (\(allProblems.count))",
                            isSelected: selectedCategory == "ALL"
                        ) {
                            selectedCategory = "ALL"
                        }

                        ForEach(repository.h99Dataset.categories) { cat in
                            filterPill(
                                title: "\(cat.labelZh) (\(cat.count))",
                                isSelected: selectedCategory == cat.id
                            ) {
                                selectedCategory = cat.id
                            }
                        }
                    }
                }

                // Difficulty & Solved Filters
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(H99DifficultyFilter.allCases) { diff in
                            filterPill(
                                title: diff.label,
                                isSelected: difficultyFilter == diff
                            ) {
                                difficultyFilter = diff
                            }
                        }
                    }
                }

                Picker("完成状态筛选", selection: $statusFilter) {
                    ForEach(H99StatusFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(14)

            HairlineDivider()

            // Problem Rows
            if filteredProblems.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.title2)
                        .foregroundStyle(palette.mutedInk)
                    Text("当前筛选条件下暂无题目")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                    Button("重置筛选") {
                        searchText = ""
                        selectedCategory = "ALL"
                        difficultyFilter = .all
                        statusFilter = .all
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredProblems) { problem in
                            problemListRow(problem)
                            HairlineDivider()
                                .padding(.leading, 14)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func problemListRow(_ problem: H99Problem) -> some View {
        let isSelected = activeProblem?.id == problem.id
        let isSolved = store.solvedH99Ids.contains(problem.id)
        let hasDraft = !(store.h99Drafts[problem.id]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        return Button {
            store.selectedH99Id = problem.id
            if horizontalSizeClass != .regular {
                if reduceMotion {
                    isShowingCompactWorkspace = true
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        isShowingCompactWorkspace = true
                    }
                }
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .center, spacing: 6) {
                    Text(problem.displayNumber)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)

                    if isSolved {
                        Circle()
                            .fill(palette.verified)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel("已解决")
                    } else if hasDraft {
                        Circle()
                            .strokeBorder(palette.accent, lineWidth: 1.5)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel("有本地草稿")
                    }
                }
                .frame(width: 36)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(problem.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: isSelected ? .semibold : .medium, bold: .bold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 4)

                        if let diff = problem.difficulty, !diff.isEmpty {
                            Text(diff)
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(difficultyToneColor(diff))
                        }
                    }

                    Text(problem.zhSummary)
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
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
        .accessibilityLabel("\(problem.displayNumber) \(problem.title)，\(problem.difficultyLabel)\(isSolved ? "，已解决" : "")")
    }

    // MARK: - Right Pane: Problem Workspace

    private func problemWorkspacePane(for problem: H99Problem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                problemHeaderSection(for: problem)
                problemStatementSection(for: problem)
                progressiveHintsSection(for: problem)
                interactiveEditorSection(for: problem)
                canonicalSolutionsSection(for: problem)
                relatedLinksSection(for: problem)
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    // MARK: 1. Problem Header

    private func problemHeaderSection(for problem: H99Problem) -> some View {
        let isSolved = store.solvedH99Ids.contains(problem.id)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                EditorialBadge(problem.displayNumber, tone: .accent)
                EditorialBadge(problem.categoryZh, tone: .neutral)
                EditorialBadge(problem.difficultyLabel, tone: difficultyBadgeTone(problem.difficulty))

                Spacer(minLength: 8)

                Button {
                    store.toggleH99Solved(problem.id)
                } label: {
                    Label(
                        isSolved ? "已解决" : "标记已解决",
                        systemImage: isSolved ? "checkmark.seal.fill" : "checkmark.circle"
                    )
                }
                .buttonStyle(
                    EditorialOutlineButtonStyle(
                        compact: true,
                        tint: isSolved ? palette.verified : palette.accent
                    )
                )
                .accessibilityLabel(isSolved ? "取消已解决标记" : "标记 \(problem.displayNumber) 为已解决")
            }

            Text(problem.title)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
                .textSelection(.enabled)

            Text(problem.zhSummary)
                .font(EditorialFonts.leadProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)

            HairlineDivider(structural: true)
        }
    }

    // MARK: 2. Problem Description, Definitions & Examples

    private func problemStatementSection(for problem: H99Problem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: problem.group,
                title: "题目要求与示例"
            )

            if !problem.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(problem.description)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
            }

            if !problem.definitions.isEmpty {
                let defsCode = problem.definitions.joined(separator: "\n\n")
                CodePlateView(
                    title: "题目给定类型与辅助定义",
                    code: defsCode,
                    onRunInGhci: { code in
                        store.openInGhci(code: code, command: .eval, autoRun: true)
                    }
                )
            }

            if !problem.examplesHaskell.isEmpty {
                ForEach(Array(problem.examplesHaskell.enumerated()), id: \.offset) { idx, example in
                    let runnable = Self.extractRunnableHaskell(from: example)
                    CodePlateView(
                        title: problem.examplesHaskell.count == 1 ? "Haskell 交互示例" : "Haskell 交互示例 #\(idx + 1)",
                        code: runnable,
                        displayCode: example,
                        onRunInGhci: { code in
                            store.openInGhci(code: code, command: .eval, autoRun: true)
                        }
                    )
                }
            } else if !problem.examplesOther.isEmpty {
                ForEach(problem.examplesOther) { other in
                    CodePlateView(
                        title: "参考示例（\(other.lang)）",
                        code: other.text,
                        languageLabel: other.lang
                    )
                }
            }
        }
    }

    // MARK: 3. Progressive Hints

    private func progressiveHintsSection(for problem: H99Problem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "PROGRESSIVE HINTS",
                title: "渐进式提示",
                subtitle: "按需逐层展开，保留独立推导函数签名的乐趣。"
            )

            hintDisclosureRow(
                step: "01",
                title: "解题思路提示",
                isExpanded: $showApproachHint
            ) {
                Text(problem.hints.approach)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5)
            }

            hintDisclosureRow(
                step: "02",
                title: "推荐类型签名",
                isExpanded: $showSignatureHint
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(problem.hints.signature)
                            .font(EditorialFonts.codeBody)
                            .foregroundStyle(palette.codeInk)
                            .textSelection(.enabled)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .draggable(problem.hints.signature)

                    HStack(spacing: 10) {
                        Button("插入到编辑区", systemImage: "text.insert") {
                            insertSnippetIntoDraft(problem.hints.signature)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                        Button("复制签名", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = problem.hints.signature
                        }
                        .buttonStyle(EditorialGhostButtonStyle())
                    }
                }
            }

            if !problem.hints.keywords.isEmpty {
                hintDisclosureRow(
                    step: "03",
                    title: "核心关键词与 Prelude 工具",
                    isExpanded: $showKeywordsHint
                ) {
                    H99FlowChipLayout(spacing: 8) {
                        ForEach(problem.hints.keywords, id: \.self) { keyword in
                            Button {
                                store.jumpToHackage(query: keyword)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(keyword)
                                        .font(EditorialFonts.codeCaption)
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption2)
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel("在 Hackage 中搜索 \(keyword)")
                        }
                    }
                }
            }
        }
    }

    private func hintDisclosureRow<Content: View>(
        step: String,
        title: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if reduceMotion {
                    isExpanded.wrappedValue.toggle()
                } else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        isExpanded.wrappedValue.toggle()
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Text(step)
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                    Text(title)
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("\(title)，\(isExpanded.wrappedValue ? "已展开" : "已折叠")")

            if isExpanded.wrappedValue {
                HairlineDivider()
                content()
                    .padding(14)
            }
        }
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: 4. Interactive Haskell Editor & Inline Console

    private func interactiveEditorSection(for problem: H99Problem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "HASKELL WORKSPACE",
                title: "交互式编码与验证区",
                subtitle: "支持键盘输入、Apple Pencil 随手写（Scribble）以及拖拽代码片段放入；草稿自动按题号持久化。"
            )

            VStack(alignment: .leading, spacing: 0) {
                // Editor Top Bar
                HStack(spacing: 8) {
                    Text("Draft · \(problem.displayNumber).hs")
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.codeAccent)

                    Spacer()

                    if isDropTargeted {
                        Label("松开以插入代码片段", systemImage: "plus.square.on.square")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.codeAccent)
                    } else {
                        Text("引擎：\(store.ghciEnginePreference.shortName)")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.codeMuted)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.04))

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 1)

                // Monospaced TextEditor (Scribble natively enabled on iPadOS)
                TextEditor(text: $draftCode)
                    .font(EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 168, maxHeight: 280)
                    .padding(12)
                    .onChange(of: draftCode) { _, newValue in
                        store.saveH99Draft(newValue, for: problem.id)
                    }
                    .accessibilityLabel("H-99 \(problem.displayNumber) Haskell 代码编辑器")
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? palette.codeAccent : (palette.isDark ? palette.structuralRule : Color(hex: "#1A1B1E").opacity(0.22)),
                        lineWidth: isDropTargeted ? 2.2 : 1
                    )
            )
            .dropDestination(for: String.self) { items, _ in
                guard let first = items.first, !first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return false
                }
                insertSnippetIntoDraft(first)
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }

            // Action Bar
            H99FlowChipLayout(spacing: 10) {
                Button {
                    runDraft(command: .eval)
                } label: {
                    HStack(spacing: 6) {
                        if isRunningDraft && draftEvalCommand == .eval {
                            ProgressView()
                                .controlSize(.small)
                                .tint(palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                        } else {
                            Image(systemName: "play.fill")
                        }
                        Text("运行代码")
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .disabled(isRunningDraft || draftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityLabel("运行当前 Haskell 草稿")

                Button {
                    runDraft(command: .type)
                } label: {
                    Label(":t 类型推导", systemImage: "function")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .disabled(isRunningDraft || draftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("推导当前表达式类型")

                Button {
                    store.openInGhci(code: draftCode, command: .eval, autoRun: true)
                } label: {
                    Label("发送到 GHCi 抽屉", systemImage: "sidebar.right")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .disabled(draftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    resetDraft(for: problem)
                } label: {
                    Label("重置草稿", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.warn))
                .accessibilityLabel("重置当前题目草稿")
            }

            // Inline Output Console
            if let result = draftEvalResult {
                inlineOutputConsole(result: result, command: draftEvalCommand)
            }
        }
    }

    private func inlineOutputConsole(result: GhciEvalResult, command: GhciCommand) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                EditorialBadge(
                    result.ok ? "求值成功" : "编译 / 运行错误",
                    tone: result.ok ? .verified : .fault,
                    systemImage: result.ok ? "checkmark.circle" : "xmark.octagon"
                )
                EditorialBadge(result.engine.displayLabel, tone: result.engine == .haskellPlayground ? .accent : .neutral)
                EditorialBadge("\(result.elapsedMs) ms", tone: .neutral)

                Spacer()

                Button {
                    let copyText = [result.inferredType, result.stdout, result.stderr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n")
                    UIPasteboard.general.string = copyText
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制输出结果")
            }

            if let notice = result.fallbackNotice, !notice.isEmpty {
                Label(notice, systemImage: "info.circle")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.warn)
            }

            if let inferred = result.inferredType, !inferred.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(command == .kind ? "推导 Kind" : "推导类型 (:t)")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(inferred)
                            .font(EditorialFonts.codeInline)
                            .foregroundStyle(palette.ink)
                            .textSelection(.enabled)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            if !result.stdout.isEmpty {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(result.stdout)
                        .font(EditorialFonts.codeBody)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .padding(12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if !result.stderr.isEmpty {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(result.stderr)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.fault)
                        .textSelection(.enabled)
                        .padding(12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.faultTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.fault.opacity(0.35), lineWidth: 1)
                )
            }
        }
        .padding(14)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(result.ok ? palette.verified.opacity(0.38) : palette.fault.opacity(0.42), lineWidth: 1)
        )
    }

    // MARK: 5. Canonical Multi-Solution Comparison

    private func canonicalSolutionsSection(for problem: H99Problem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "CANONICAL SOLUTIONS",
                title: "经典多解对比",
                subtitle: problem.solutions.isEmpty ? nil : "共收录 \(problem.solutions.count) 种社区代表解法，可对比递归、折叠与点无关风格。"
            )

            if !problem.solutions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(problem.solutions) { sol in
                            let isSelected = selectedSolutionVariant == sol.variant
                            Button {
                                selectedSolutionVariant = sol.variant
                            } label: {
                                Text("解法 \(sol.variant)")
                                    .font(EditorialFonts.codeCaption)
                                    .fontWeight(isSelected ? .semibold : .regular)
                                    .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.ink)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isSelected ? palette.accent : palette.folio)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                        }
                    }
                }

                if let activeSol = problem.solutions.first(where: { $0.variant == selectedSolutionVariant }) ?? problem.solutions.first {
                    if !activeSol.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(activeSol.note)
                            .font(EditorialFonts.captionProse)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.linen, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    CodePlateView(
                        title: "标准参考解法 · Variant \(activeSol.variant)",
                        code: activeSol.code,
                        onRunInGhci: { code in
                            store.openInGhci(code: code, command: .eval, autoRun: true)
                        },
                        onCheckType: { code in
                            store.openInGhci(code: code, command: .type, autoRun: true)
                        }
                    )

                    HStack(spacing: 10) {
                        Button("载入到编辑区试验", systemImage: "square.and.arrow.down") {
                            draftCode = activeSol.code
                            store.saveH99Draft(activeSol.code, for: problem.id)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                        if let solURL = URL(string: problem.solutionsUrl), !problem.solutionsUrl.isEmpty {
                            Button("Haskell Wiki 原解", systemImage: "safari") {
                                openURL(solURL)
                            }
                            .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(problem.noSolutionNote ?? "此题为开放讨论或设计类练习，暂无单一标准解。")
                        .font(EditorialFonts.bodyProse)
                        .foregroundStyle(palette.secondaryInk)

                    if let groupURL = URL(string: problem.groupUrl), !problem.groupUrl.isEmpty {
                        Button("在 Haskell Wiki 查看讨论", systemImage: "safari") {
                            openURL(groupURL)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.folio, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 1)
                )
            }
        }
    }

    // MARK: 6. Deep Links (Related Chapters & Reduction Scenario)

    private func relatedLinksSection(for problem: H99Problem) -> some View {
        let hasChapters = !problem.relatedChapters.isEmpty
        let reduction = problem.relatedReductionId.flatMap { repository.reductionScenario(id: $0) }

        return Group {
            if hasChapters || reduction != nil {
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(
                        eyebrow: "CROSS REFERENCES",
                        title: "关联章节与归约实验"
                    )

                    H99FlowChipLayout(spacing: 8) {
                        ForEach(problem.relatedChapters, id: \.self) { chapterId in
                            let chapterTitle = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            Button {
                                store.jumpToChapter(chapterId)
                            } label: {
                                Label("Ch.\(String(format: "%02d", chapterId)) · \(chapterTitle)", systemImage: "book.closed")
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

                        if let reduction {
                            Button {
                                store.jumpToReduction(reduction.id)
                            } label: {
                                Label("归约实验 · \(reduction.shortTitle)", systemImage: "arrow.triangle.branch")
                                    .font(EditorialFonts.captionProse)
                                    .foregroundStyle(palette.ink)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(palette.folio, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(palette.structuralRule, lineWidth: 1)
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

    // MARK: - Empty / Loading States

    private var emptyLoadingState: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("正在载入 H-99 题库…")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var placeholderDetailView: some View {
        VStack(spacing: 12) {
            Image(systemName: "terminal")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
            Text("请从左侧选择一道 H-99 题目开始练习")
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helper Views & Actions

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.secondaryInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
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

    private func difficultyBadgeTone(_ difficulty: String?) -> EditorialBadgeTone {
        switch difficulty {
        case "*": return .verified
        case "**": return .warn
        case "***": return .fault
        default: return .neutral
        }
    }

    private func difficultyToneColor(_ difficulty: String) -> Color {
        switch difficulty {
        case "*": return palette.verified
        case "**": return palette.warn
        case "***": return palette.fault
        default: return palette.mutedInk
        }
    }

    private func syncWorkspaceForCurrentProblem() {
        guard let problem = activeProblem else { return }
        if store.selectedH99Id != problem.id {
            store.selectedH99Id = problem.id
        }

        if let saved = store.h99Drafts[problem.id], !saved.isEmpty {
            draftCode = saved
        } else {
            draftCode = Self.starterTemplate(for: problem)
        }

        showApproachHint = false
        showSignatureHint = false
        showKeywordsHint = false
        selectedSolutionVariant = problem.solutions.first?.variant ?? 1
        draftEvalResult = nil
    }

    private func resetDraft(for problem: H99Problem) {
        let template = Self.starterTemplate(for: problem)
        draftCode = template
        store.h99Drafts.removeValue(forKey: problem.id)
        draftEvalResult = nil
    }

    private func insertSnippetIntoDraft(_ snippet: String) {
        let cleaned = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        if draftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draftCode = cleaned
        } else {
            draftCode += "\n\n" + cleaned
        }
        if let problem = activeProblem {
            store.saveH99Draft(draftCode, for: problem.id)
        }
    }

    private func runDraft(command: GhciCommand) {
        let codeToRun = draftCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !codeToRun.isEmpty else { return }

        draftEvalCommand = command
        isRunningDraft = true

        Task {
            let result = await store.runtimeService.evaluate(
                code: codeToRun,
                command: command,
                preference: store.ghciEnginePreference
            )
            await MainActor.run {
                draftEvalResult = result
                isRunningDraft = false
            }
        }
    }

    private func navigateAdjacentProblem(offset: Int) {
        let list = filteredProblems.isEmpty ? allProblems : filteredProblems
        guard let current = activeProblem,
              let idx = list.firstIndex(where: { $0.id == current.id }) else { return }
        let nextIdx = idx + offset
        if list.indices.contains(nextIdx) {
            store.selectedH99Id = list[nextIdx].id
        }
    }

    private static func starterTemplate(for problem: H99Problem) -> String {
        var lines: [String] = ["-- \(problem.displayNumber): \(problem.title)"]
        if !problem.definitions.isEmpty {
            lines.append(problem.definitions.joined(separator: "\n"))
        }
        let sig = problem.hints.signature.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sig.isEmpty {
            lines.append(sig)
        }
        if let firstExample = problem.examplesHaskell.first {
            let expr = extractRunnableHaskell(from: firstExample)
            if !expr.isEmpty {
                lines.append("-- 测试表达式：")
                lines.append("-- \(expr.components(separatedBy: .newlines).first ?? expr)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func extractRunnableHaskell(from example: String) -> String {
        let promptPrefixes = ["λ> ", "Prelude> ", "ghci> ", "*Main> ", "> "]
        let lines = example.components(separatedBy: .newlines)
        var extracted: [String] = []
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            for prefix in promptPrefixes where trimmed.hasPrefix(prefix) {
                let expr = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                if !expr.isEmpty {
                    extracted.append(expr)
                }
                break
            }
        }
        if !extracted.isEmpty {
            return extracted.joined(separator: "\n")
        }
        return example
    }
}

// MARK: - Lightweight Wrapping Flow Layout (iPadOS 17.0+)

private struct H99FlowChipLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                maxRowWidth = max(maxRowWidth, currentX - spacing)
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
        maxRowWidth = max(maxRowWidth, max(0, currentX - spacing))
        let resolvedWidth = proposal.width ?? maxRowWidth
        return CGSize(width: resolvedWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
    }
}
