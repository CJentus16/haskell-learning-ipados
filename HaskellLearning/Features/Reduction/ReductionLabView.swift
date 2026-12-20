import SwiftUI
import UIKit

// MARK: - Unified Native Sidebar (`ReductionSidebarView`)

/// Native iPadOS sidebar directory for Equational Reduction Lab.
/// Renders inside the ONE root `NavigationSplitView` sidebar using shared `StudioSidebar*`
/// primitives — 100% consistent with Reader, Typeclass, Hackage, Patterns, and Flashcards.
public struct ReductionSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchQuery: String = ""
    @State private var selectedCategoryId: String = ReductionScenarioCategory.all.id

    // Cached index rebuilt ONLY when repository dataset count changes (never inside `body`)
    @State private var indexedScenarios: [IndexedReductionScenario] = []
    @State private var categoryCounts: [ReductionScenarioCategory: Int] = [:]
    @State private var totalVariantCount: Int = 0

    public init() {}

    // MARK: - Derived Selections

    private var activeScenarioId: String? {
        store.selectedReductionId ?? repository.reductionScenarios.first?.id
    }

    private var filterOptions: [StudioSidebarFilterOption] {
        [
            StudioSidebarFilterOption(
                id: ReductionScenarioCategory.all.id,
                title: ReductionScenarioCategory.all.title,
                count: indexedScenarios.count
            ),
            StudioSidebarFilterOption(
                id: ReductionScenarioCategory.laziness.id,
                title: ReductionScenarioCategory.laziness.title,
                count: categoryCounts[.laziness, default: 0]
            ),
            StudioSidebarFilterOption(
                id: ReductionScenarioCategory.folds.id,
                title: ReductionScenarioCategory.folds.title,
                count: categoryCounts[.folds, default: 0]
            ),
            StudioSidebarFilterOption(
                id: ReductionScenarioCategory.monadic.id,
                title: ReductionScenarioCategory.monadic.title,
                count: categoryCounts[.monadic, default: 0]
            ),
            StudioSidebarFilterOption(
                id: ReductionScenarioCategory.structure.id,
                title: ReductionScenarioCategory.structure.title,
                count: categoryCounts[.structure, default: 0]
            ),
        ]
    }

    private var filteredGroups: [ReductionScenarioGroup] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let category = ReductionScenarioCategory(rawValue: selectedCategoryId) ?? .all

        let matched = indexedScenarios.filter { entry in
            if category != .all && entry.category != category {
                return false
            }
            if query.isEmpty { return true }
            return entry.searchText.contains(query)
        }

        let ordered: [ReductionScenarioCategory] = [.laziness, .folds, .monadic, .structure]
        return ordered.compactMap { cat in
            let items = matched.filter { $0.category == cat }
            guard !items.isEmpty else { return nil }
            return ReductionScenarioGroup(category: cat, items: items)
        }
    }

    // MARK: - Body

    public var body: some View {
        let groups = filteredGroups

        List {
            Section {
                StudioSidebarHeader(
                    subtitle: "\(indexedScenarios.count) 组等式归约 · \(totalVariantCount) 个对比变体",
                    controls: {
                        StudioSidebarFilterStrip(
                            options: filterOptions,
                            selection: $selectedCategoryId
                        )
                    }
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 6, trailing: 10))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if repository.reductionScenarios.isEmpty {
                StudioSidebarEmptyState(
                    systemImage: "arrow.triangle.branch",
                    title: "正在载入归约场景",
                    message: "Call-by-Need、Fold、Monad 与不动点模型即将就绪。",
                    resetLabel: nil,
                    onReset: nil
                )
            } else if groups.isEmpty {
                StudioSidebarEmptyState(
                    systemImage: "magnifyingglass",
                    title: "未找到匹配的归约场景",
                    message: "尝试搜索 foldl、thunk、monad、zipper 或重置筛选。",
                    resetLabel: "重置筛选"
                ) {
                    searchQuery = ""
                    selectedCategoryId = ReductionScenarioCategory.all.id
                }
            } else {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { entry in
                            let item = entry.scenario
                            let isSelected = activeScenarioId == item.id

                            StudioSidebarRow(
                                title: item.shortTitle,
                                subtitle: item.enTitle,
                                isSelected: isSelected,
                                action: {
                                    selectScenario(item)
                                },
                                leading: {
                                    StudioSidebarIndexBadge(item.num, isSelected: isSelected)
                                },
                                trailing: {
                                    Text("\(item.variants.count) 变体")
                                        .font(EditorialFonts.monoBadge)
                                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                        .fixedSize()
                                }
                            )
                        }
                    } header: {
                        StudioSidebarSectionHeader(
                            group.category.title,
                            countText: "\(group.items.count)"
                        )
                    }
                }
            }
        }
        .studioSidebarStyle(title: "归约步进")
        .searchable(
            text: $searchQuery,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索场景、表达式或规则"
        )
        .onAppear {
            rebuildCacheIfNeeded()
            ensureValidSelection()
        }
        .onChange(of: repository.reductionScenarios.count) { _, _ in
            rebuildCacheIfNeeded()
            ensureValidSelection()
        }
    }

    // MARK: - Actions & Cache

    private func selectScenario(_ scenario: ReductionScenario) {
        guard store.selectedReductionId != scenario.id else { return }
        if reduceMotion {
            store.selectedReductionId = scenario.id
        } else {
            withAnimation(EditorialMotion.quick) {
                store.selectedReductionId = scenario.id
            }
        }
    }

    private func ensureValidSelection() {
        if store.selectedReductionId == nil, let first = repository.reductionScenarios.first {
            store.selectedReductionId = first.id
        }
    }

    private func rebuildCacheIfNeeded() {
        let scenarios = repository.reductionScenarios
        guard indexedScenarios.count != scenarios.count else { return }

        var built: [IndexedReductionScenario] = []
        built.reserveCapacity(scenarios.count)
        var counts: [ReductionScenarioCategory: Int] = [:]
        var variantsSum = 0

        for scenario in scenarios {
            variantsSum += scenario.variants.count
            let exprs = scenario.variants.map(\.expression).joined(separator: " ")
            let rules = scenario.variants.flatMap { $0.steps.map(\.rule) }.joined(separator: " ")
            let searchText = "\(scenario.num) \(scenario.title) \(scenario.shortTitle) \(scenario.enTitle) \(scenario.tagline) \(exprs) \(rules)".lowercased()
            let category = ReductionScenarioClassifier.category(for: scenario.id)
            counts[category, default: 0] += 1
            built.append(
                IndexedReductionScenario(
                    scenario: scenario,
                    category: category,
                    searchText: searchText
                )
            )
        }

        indexedScenarios = built
        categoryCounts = counts
        totalVariantCount = variantsSum
    }
}

// MARK: - Spacious Native Detail Workspace (`ReductionDetailView`)

/// Full-width iPadOS Equational Reduction Studio workspace.
/// Laser-focused on interactive Call-by-Need equational derivation with a calm 3-tier hierarchy
/// and native detail toolbar actions (Copy full Markdown proof & Reset).
public struct ReductionDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var activeVariantIndex: Int = 0
    @State private var resetNonce: Int = 0
    @State private var canReset: Bool = false
    @State private var didCopyProof: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    public init() {}

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return repository.reductionScenarios.first
    }

    public var body: some View {
        ScrollView {
            if let scenario = activeScenario {
                let category = ReductionScenarioClassifier.category(for: scenario.id)
                let suggestedTypeclassId = ReductionScenarioClassifier.suggestedTypeclass(for: scenario.id)
                let relatedChapter = repository.chapter(id: scenario.relatedChapterId)
                let relatedTypeclass = suggestedTypeclassId.flatMap { repository.typeclassNode(id: $0) }
                let chapterLinkTitle: String = {
                    if let ch = relatedChapter {
                        return "第 \(ch.formattedNumber) 章 · \(ch.title)"
                    }
                    return scenario.relatedChapterLabel
                }()

                ReductionStepperView(
                    scenario: scenario,
                    categoryTitle: category.title,
                    resetNonce: resetNonce,
                    relatedChapterTitle: chapterLinkTitle,
                    relatedTypeclassId: relatedTypeclass?.id,
                    relatedTypeclassKind: relatedTypeclass?.kindShort,
                    onActiveVariantChange: { idx in
                        activeVariantIndex = idx
                    },
                    onCanResetChange: { resettable in
                        if canReset != resettable {
                            canReset = resettable
                        }
                    },
                    onJumpToChapter: { chapterId in
                        store.jumpToChapter(chapterId)
                    },
                    onJumpToTypeclass: { typeclassId in
                        store.jumpToTypeclass(typeclassId)
                    }
                )
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
                .padding(.top, 20)
                .padding(.bottom, 36)
                .frame(maxWidth: .infinity, alignment: .center)
            } else {
                emptyDetailPlaceholder
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    copyFullProof()
                } label: {
                    Label(
                        didCopyProof ? "已复制推导" : "复制推导",
                        systemImage: didCopyProof ? "checkmark" : "doc.on.doc"
                    )
                }
                .disabled(activeScenario == nil)
                .accessibilityLabel(didCopyProof ? "已复制完整等式推导" : "复制完整 Markdown 等式推导")

                Button {
                    resetNonce &+= 1
                } label: {
                    Label("重置", systemImage: "arrow.counterclockwise")
                }
                .disabled(activeScenario == nil || !canReset)
                .accessibilityLabel("重置当前归约步骤")
            }
        }
        .onChange(of: store.selectedReductionId) { _, _ in
            activeVariantIndex = 0
            canReset = false
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    private var emptyDetailPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
            Text("请选择一组等式归约场景")
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)
            Text("从左侧目录任选一个 Haskell 求值模型，观察每一步 Redex 归约与堆状态演进。")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .padding(.top, 100)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private func copyFullProof() {
        guard let scenario = activeScenario else { return }
        let markdown = ReductionStepperView.formatFullProofMarkdown(
            scenario: scenario,
            variantIndex: activeVariantIndex
        )
        guard !markdown.isEmpty else { return }
        UIPasteboard.general.string = markdown
        didCopyProof = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                didCopyProof = false
            }
        }
    }
}

// MARK: - Lightweight Classification & Cached Sidebar Models

private enum ReductionScenarioCategory: String, CaseIterable, Identifiable, Hashable {
    case all
    case laziness
    case folds
    case monadic
    case structure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .laziness: return "惰性与求值"
        case .folds: return "折叠与流"
        case .monadic: return "函子与单子"
        case .structure: return "组合与结构"
        }
    }
}

private struct IndexedReductionScenario: Identifiable {
    let scenario: ReductionScenario
    let category: ReductionScenarioCategory
    let searchText: String

    var id: String { scenario.id }
}

private struct ReductionScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedReductionScenario]

    var id: String { category.id }
}

private enum ReductionScenarioClassifier {
    static func category(for id: String) -> ReductionScenarioCategory {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq":
            return .laziness
        case "fold-comparison", "foldr-infinite-any", "infinite-fibs":
            return .folds
        case "monad-desugar", "state-monad-threading", "applicative-validation",
             "list-comprehension-desugar", "applicative-lift":
            return .monadic
        default:
            return .structure
        }
    }

    static func suggestedTypeclass(for id: String) -> String? {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq":
            return "Eq"
        case "fold-comparison", "foldr-infinite-any":
            return "Foldable"
        case "monad-desugar":
            return "Monad"
        case "list-comprehension-desugar":
            return "MonadPlus"
        case "state-monad-threading":
            return "MonadState"
        case "applicative-validation", "applicative-lift":
            return "Applicative"
        case "adt-zipper":
            return "Functor"
        case "currying-compose", "fix-combinator":
            return "Category"
        case "dlist-append":
            return "Monoid"
        case "infinite-fibs":
            return "Traversable"
        default:
            return "Monad"
        }
    }
}
