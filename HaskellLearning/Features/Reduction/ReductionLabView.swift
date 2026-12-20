import AVFoundation
import AVKit
import SwiftUI

// MARK: - Reduction Lab Studio View

/// Unified iPadOS editorial studio combining:
/// 1. **等式归约步进实验台** — 14 Call-by-Need, Fold, Monad, Applicative, Zipper & Fixed-Point
///    equational reduction scenarios with on-demand companion motion plates and curriculum deep links.
/// 2. **数学动效放映厅** — Single-stage ProMotion gallery for bundled Manim HD MP4 films (`AVKit`)
///    and interactive vector Lottie plates (zero simultaneous multi-canvas redraws).
///
/// Shares the exact unified `EditorialCatalogLayout` / `EditorialCatalogHeader` / `EditorialCatalogRow`
/// directory system used across Reader, Hackage, Typeclass, and Mastery.
public struct ReductionLabView: View {
    private enum LabSection: String, CaseIterable, Identifiable {
        case stepper
        case cinema

        var id: String { rawValue }

        var title: String {
            switch self {
            case .stepper: return "等式归约"
            case .cinema: return "动效放映厅"
            }
        }

        var systemImage: String {
            switch self {
            case .stepper: return "arrow.triangle.branch"
            case .cinema: return "film.stack"
            }
        }
    }

    private enum CinemaFilter: String, CaseIterable, Identifiable {
        case all
        case video
        case lottie

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部"
            case .video: return "Manim 短片"
            case .lottie: return "Lottie 矢量"
            }
        }
    }

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive

    @State private var activeSection: LabSection = .stepper
    @State private var searchQuery: String = ""
    @State private var scenarioCategoryId: String = ReductionScenarioCategory.all.id
    @State private var cinemaFilterId: String = CinemaFilter.all.id
    @State private var selectedCinemaId: String? = nil
    @State private var isCompactCatalogPresented: Bool = false

    // On-demand companion Lottie plate (collapsed by default -> 0% idle GPU/CPU cost in stepper)
    @State private var showCompanionPlate: Bool = false

    // Cached indexes rebuilt ONLY when repository datasets change (never inside `body`)
    @State private var indexedScenarios: [IndexedScenario] = []
    @State private var indexedScenariosById: [String: IndexedScenario] = [:]
    @State private var categoryCounts: [ReductionScenarioCategory: Int] = [:]
    @State private var lottieByResourceName: [String: AnimationManifestItem] = [:]
    @State private var indexedCinemaItems: [IndexedCinemaItem] = []

    public init() {}

    // MARK: - Derived Lightweight Selections

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return repository.reductionScenarios.first
    }

    private var activeCinemaItem: AnimationManifestItem? {
        if let selectedCinemaId,
           let matched = repository.animation(id: selectedCinemaId) {
            return matched
        }
        return repository.videoAnimations.first ?? repository.lottieAnimations.first
    }

    private var filteredScenarioGroups: [ScenarioGroup] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let selectedCategory = ReductionScenarioCategory(rawValue: scenarioCategoryId) ?? .all

        let matched = indexedScenarios.filter { entry in
            if selectedCategory != .all && entry.category != selectedCategory {
                return false
            }
            if query.isEmpty { return true }
            return entry.searchText.contains(query)
        }

        let orderedCategories: [ReductionScenarioCategory] = [.laziness, .folds, .monadic, .structure]
        return orderedCategories.compactMap { cat in
            let items = matched.filter { $0.category == cat }
            guard !items.isEmpty else { return nil }
            return ScenarioGroup(category: cat, items: items)
        }
    }

    private var filteredCinemaGroups: [CinemaGroup] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let selectedFilter = CinemaFilter(rawValue: cinemaFilterId) ?? .all

        let matched = indexedCinemaItems.filter { entry in
            switch selectedFilter {
            case .all: break
            case .video: guard entry.item.isVideo else { return false }
            case .lottie: guard entry.item.isLottie else { return false }
            }
            if query.isEmpty { return true }
            return entry.searchText.contains(query)
        }

        var groups: [CinemaGroup] = []
        let videos = matched.filter { $0.item.isVideo }
        if !videos.isEmpty {
            groups.append(CinemaGroup(id: "video", title: "Manim 高清短片", items: videos))
        }
        let lotties = matched.filter { $0.item.isLottie }
        if !lotties.isEmpty {
            groups.append(CinemaGroup(id: "lottie", title: "Lottie 交互矢量", items: lotties))
        }
        return groups
    }

    private var compactSelectionTitle: String? {
        switch activeSection {
        case .stepper:
            if let s = activeScenario {
                return "\(s.num) · \(s.shortTitle)"
            }
            return nil
        case .cinema:
            return activeCinemaItem?.title
        }
    }

    // MARK: - Body

    public var body: some View {
        EditorialCatalogLayout(
            sidebarWidth: EditorialMetrics.catalogWidth,
            compactTitle: activeSection == .stepper ? "归约目录" : "动效目录",
            compactSelectionTitle: compactSelectionTitle,
            isCompactCatalogPresented: $isCompactCatalogPresented
        ) {
            unifiedCatalogSidebar
        } detail: {
            detailWorkspace
        }
        .onAppear {
            rebuildCachesIfNeeded()
            ensureValidSelections()
        }
        .onChange(of: repository.reductionScenarios.count) { _, _ in
            rebuildCachesIfNeeded()
            ensureValidSelections()
        }
        .onChange(of: repository.animationsManifest.count) { _, _ in
            rebuildCachesIfNeeded()
            ensureValidSelections()
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active && showCompanionPlate {
                showCompanionPlate = false
            }
        }
    }

    // MARK: - Unified Catalog Sidebar

    private var unifiedCatalogSidebar: some View {
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: activeSection == .stepper ? "REDUCTION LAB" : "MOTION CINEMA",
                title: "归约与数学动效",
                subtitle: "\(repository.reductionScenarios.count) 组等式归约 · \(repository.animationsManifest.count) 部交互动效",
                controls: {
                    VStack(alignment: .leading, spacing: 8) {
                        // Primary studio mode toggle using unified filter chips
                        HStack(spacing: 6) {
                            ForEach(LabSection.allCases) { section in
                                let count = section == .stepper
                                    ? repository.reductionScenarios.count
                                    : repository.animationsManifest.count
                                EditorialCatalogFilterChip(
                                    title: section.title,
                                    count: count,
                                    systemImage: section.systemImage,
                                    isSelected: activeSection == section
                                ) {
                                    switchSection(to: section)
                                }
                            }
                            Spacer(minLength: 0)
                        }

                        EditorialCatalogSearchBar(
                            text: $searchQuery,
                            placeholder: activeSection == .stepper
                                ? "搜索归约场景、表达式或规则…"
                                : "搜索 Manim 短片或 Lottie 动效…"
                        )

                        if activeSection == .stepper {
                            EditorialCatalogFilterStrip(
                                options: scenarioFilterOptions,
                                selection: $scenarioCategoryId
                            )
                        } else {
                            EditorialCatalogFilterStrip(
                                options: cinemaFilterOptions,
                                selection: $cinemaFilterId
                            )
                        }
                    }
                }
            )

            HairlineDivider()

            Group {
                switch activeSection {
                case .stepper:
                    scenarioCatalogList
                case .cinema:
                    cinemaCatalogList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var scenarioFilterOptions: [EditorialCatalogFilterOption] {
        [
            EditorialCatalogFilterOption(
                id: ReductionScenarioCategory.all.id,
                title: ReductionScenarioCategory.all.title,
                count: indexedScenarios.count
            ),
            EditorialCatalogFilterOption(
                id: ReductionScenarioCategory.laziness.id,
                title: ReductionScenarioCategory.laziness.title,
                count: categoryCounts[.laziness, default: 0]
            ),
            EditorialCatalogFilterOption(
                id: ReductionScenarioCategory.folds.id,
                title: ReductionScenarioCategory.folds.title,
                count: categoryCounts[.folds, default: 0]
            ),
            EditorialCatalogFilterOption(
                id: ReductionScenarioCategory.monadic.id,
                title: ReductionScenarioCategory.monadic.title,
                count: categoryCounts[.monadic, default: 0]
            ),
            EditorialCatalogFilterOption(
                id: ReductionScenarioCategory.structure.id,
                title: ReductionScenarioCategory.structure.title,
                count: categoryCounts[.structure, default: 0]
            ),
        ]
    }

    private var cinemaFilterOptions: [EditorialCatalogFilterOption] {
        [
            EditorialCatalogFilterOption(
                id: CinemaFilter.all.id,
                title: CinemaFilter.all.title,
                count: repository.animationsManifest.count
            ),
            EditorialCatalogFilterOption(
                id: CinemaFilter.video.id,
                title: CinemaFilter.video.title,
                count: repository.videoAnimations.count,
                systemImage: "film"
            ),
            EditorialCatalogFilterOption(
                id: CinemaFilter.lottie.id,
                title: CinemaFilter.lottie.title,
                count: repository.lottieAnimations.count,
                systemImage: "sparkles.tv"
            ),
        ]
    }

    @ViewBuilder
    private var scenarioCatalogList: some View {
        let groups = filteredScenarioGroups

        if repository.reductionScenarios.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "arrow.triangle.branch",
                title: "正在载入等式归约场景",
                message: "Call-by-Need、Fold、Monad 与不动点归约模型即将就绪。",
                resetLabel: nil,
                onReset: nil
            )
        } else if groups.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "magnifyingglass",
                title: "未找到匹配的归约场景",
                message: "尝试搜索 foldl、thunk、monad、zipper 或清除当前筛选。",
                resetLabel: "重置筛选"
            ) {
                searchQuery = ""
                scenarioCategoryId = ReductionScenarioCategory.all.id
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(groups) { group in
                        EditorialCatalogSectionHeader(
                            group.category.title,
                            countText: "\(group.items.count) 组"
                        )

                        ForEach(group.items) { entry in
                            let item = entry.scenario
                            let isSelected = activeScenario?.id == item.id

                            EditorialCatalogRow(
                                title: item.shortTitle,
                                subtitle: item.enTitle,
                                tags: entry.tags,
                                isSelected: isSelected,
                                action: {
                                    selectScenario(item)
                                },
                                leading: {
                                    EditorialCatalogIndexBadge(item.num, isSelected: isSelected)
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
    }

    @ViewBuilder
    private var cinemaCatalogList: some View {
        let groups = filteredCinemaGroups

        if repository.animationsManifest.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "film.stack",
                title: "暂无动效资源",
                message: "请确认 animations_manifest.json 已随包加载。",
                resetLabel: nil,
                onReset: nil
            )
        } else if groups.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "magnifyingglass",
                title: "未找到匹配的动效作品",
                message: "请调整搜索关键词或切换筛选分类。",
                resetLabel: "显示全部"
            ) {
                searchQuery = ""
                cinemaFilterId = CinemaFilter.all.id
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(groups) { group in
                        EditorialCatalogSectionHeader(
                            group.title,
                            countText: "\(group.items.count) 部"
                        )

                        ForEach(group.items) { entry in
                            let item = entry.item
                            let isSelected = activeCinemaItem?.id == item.id

                            EditorialCatalogRow(
                                title: item.title,
                                subtitle: item.subtitle,
                                tags: entry.tags,
                                isSelected: isSelected,
                                action: {
                                    selectCinemaItem(item)
                                },
                                leading: {
                                    CinemaCatalogLeadingIcon(
                                        systemImage: item.isVideo ? "film" : "sparkles.tv",
                                        isSelected: isSelected,
                                        palette: palette
                                    )
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
    }

    // MARK: - Detail Workspace

    @ViewBuilder
    private var detailWorkspace: some View {
        switch activeSection {
        case .stepper:
            stepperDetailPane
        case .cinema:
            cinemaDetailPane
        }
    }

    private var stepperDetailPane: some View {
        ScrollView {
            if let scenario = activeScenario {
                let entry = indexedScenariosById[scenario.id]

                LazyVStack(alignment: .leading, spacing: 22) {
                    scenarioOverviewHeader(scenario, category: entry?.category)

                    ReductionStepperView(scenario: scenario, compact: false)

                    companionMotionSection(for: scenario)

                    relatedCurriculumSection(
                        for: scenario,
                        suggestedTypeclassId: entry?.relatedTypeclassId
                    )
                }
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .center)
            } else {
                EditorialEmptyCatalogState(
                    systemImage: "arrow.triangle.branch",
                    title: "请选择一组等式归约场景",
                    message: "从左侧目录任选一个 Haskell 求值模型开始步进推导。",
                    resetLabel: nil,
                    onReset: nil
                )
                .padding(.top, 80)
            }
        }
    }

    private func scenarioOverviewHeader(_ scenario: ReductionScenario, category: ReductionScenarioCategory?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                EditorialBadge("场景 \(scenario.num)", tone: .accent, systemImage: "arrow.triangle.branch")
                if let category, category != .all {
                    EditorialBadge(category.title, tone: .neutral)
                }
                Text(scenario.enTitle)
                    .font(EditorialFonts.codeCaption)
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }

            Text(scenario.title)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)

            Text(scenario.tagline)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func companionMotionSection(for scenario: ReductionScenario) -> some View {
        let spec = companionAnimationSpec(for: scenario)

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "COMPANION MOTION PLATE",
                title: "配套交互矢量图板",
                subtitle: "按需展开观察求值结构的动态演变，收起时零后台渲染开销。"
            ) {
                HStack(spacing: 8) {
                    Button {
                        if reduceMotion {
                            showCompanionPlate.toggle()
                        } else {
                            withAnimation(EditorialMotion.snappy) {
                                showCompanionPlate.toggle()
                            }
                        }
                    } label: {
                        Label(
                            showCompanionPlate ? "收起图板" : "展开动效图板",
                            systemImage: showCompanionPlate ? "chevron.up" : "play.rectangle"
                        )
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    .accessibilityLabel(showCompanionPlate ? "收起配套动效图板" : "展开配套交互矢量图板")

                    Button {
                        openInCinema(resourceName: spec.resourceName)
                    } label: {
                        Label("放映厅", systemImage: "film.stack")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                    .accessibilityLabel("前往数学动效放映厅查看全部动效与短片")
                }
            }

            if showCompanionPlate && isWorkspaceActive {
                LottieInteractivePlateView(
                    name: spec.resourceName,
                    title: spec.title,
                    subtitle: spec.subtitle,
                    concepts: spec.concepts,
                    isDarkTheme: palette.isDark
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            } else {
                // Lightweight zero-cost editorial preview card when collapsed
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.accentTint)
                        Image(systemName: "waveform.path.ecg.rectangle")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(palette.accent)
                    }
                    .frame(width: 48, height: 48)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(spec.title)
                            .font(EditorialFonts.cardTitle)
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        Text(spec.subtitle)
                            .font(EditorialFonts.captionProse)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 8)

                    Button {
                        if reduceMotion {
                            showCompanionPlate = true
                        } else {
                            withAnimation(EditorialMotion.snappy) {
                                showCompanionPlate = true
                            }
                        }
                    } label: {
                        Label("加载交互图板", systemImage: "play.fill")
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }
                .padding(16)
                .background(
                    palette.folio,
                    in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 1)
                )
            }
        }
    }

    private func relatedCurriculumSection(for scenario: ReductionScenario, suggestedTypeclassId: String?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "CURRICULUM CONNECTIONS",
                title: "延伸精读与类型类图谱",
                subtitle: "将当前归约模型与对应专著章节和代数抽象层级互相印证。"
            )

            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: 12) {
                    relatedChapterCard(scenario)
                    relatedTypeclassCard(suggestedTypeclassId: suggestedTypeclassId)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    relatedChapterCard(scenario)
                    relatedTypeclassCard(suggestedTypeclassId: suggestedTypeclassId)
                }
            }
        }
    }

    private func relatedChapterCard(_ scenario: ReductionScenario) -> some View {
        let chapter = repository.chapter(id: scenario.relatedChapterId)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text("关联精读章节")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)
            }

            Text(scenario.relatedChapterLabel)
                .font(EditorialFonts.cardTitle)
                .foregroundStyle(palette.ink)

            if let chapter {
                Text(chapter.summary)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(3)
            }

            Spacer(minLength: 4)

            Button {
                store.jumpToChapter(scenario.relatedChapterId)
            } label: {
                Label("跳至第 \(String(format: "%02d", scenario.relatedChapterId)) 章精读", systemImage: "arrow.right")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
            .accessibilityLabel("跳转至\(scenario.relatedChapterLabel)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func relatedTypeclassCard(suggestedTypeclassId: String?) -> some View {
        let node = suggestedTypeclassId.flatMap { repository.typeclassNode(id: $0) }
            ?? repository.typeclassNode(id: "Monad")
            ?? repository.typeclassGraph.nodes.first

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text("关联类型类图谱")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)
            }

            if let node {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(node.id)
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)

                    Text(node.kindShort)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.mutedInk)
                }

                Text(node.intuition)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(3)

                Spacer(minLength: 4)

                Button {
                    store.jumpToTypeclass(node.id)
                } label: {
                    Label("在图谱中查看 \(node.id)", systemImage: "arrow.right")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                .accessibilityLabel("在类型类图谱中查看 \(node.id)")
            } else {
                Text("在交互式类型类图谱中探索 Functor、Applicative、Monad 与 Foldable 的代数关系。")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 4)

                Button {
                    store.activeMode = .typeclass
                } label: {
                    Label("前往类型类图谱", systemImage: "arrow.right")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - Single-Stage Cinema Detail Pane (Zero Multi-Canvas Overhead)

    private var cinemaDetailPane: some View {
        ScrollView {
            if let item = activeCinemaItem {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            EditorialBadge(
                                item.isVideo ? "MANIM HD FILM" : "PROMOTION VECTOR",
                                tone: .accent,
                                systemImage: item.isVideo ? "film" : "sparkles.tv"
                            )
                            EditorialBadge("时长 \(item.durationLabel)", tone: .neutral, systemImage: "clock")
                        }

                        Text(item.title)
                            .font(EditorialFonts.chapterTitle)
                            .foregroundStyle(palette.ink)

                        Text(item.subtitle)
                            .font(EditorialFonts.bodyProse)
                            .foregroundStyle(palette.secondaryInk)
                    }

                    if item.isVideo {
                        ManimVideoStageCard(
                            item: item,
                            isWorkspaceActive: isWorkspaceActive,
                            onJumpChapter: { chapterId in
                                store.jumpToChapter(chapterId)
                            }
                        )
                    } else if isWorkspaceActive {
                        VStack(alignment: .leading, spacing: 14) {
                            LottieInteractivePlateView(
                                name: item.resourceName,
                                title: item.title,
                                subtitle: item.subtitle,
                                concepts: item.concepts,
                                isDarkTheme: palette.isDark
                            )

                            cinemaMetaFooter(for: item)
                        }
                    }

                    if item.isVideo {
                        cinemaMetaFooter(for: item)
                    }
                }
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .center)
            } else {
                EditorialEmptyCatalogState(
                    systemImage: "film.stack",
                    title: "请选择一部数学动效作品",
                    message: "从左侧目录选择 Manim 高清短片或 Lottie 交互矢量图板。",
                    resetLabel: nil,
                    onReset: nil
                )
                .padding(.top, 80)
            }
        }
    }

    private func cinemaMetaFooter(for item: AnimationManifestItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.description)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if let chapterId = item.relatedChapterId {
                    Button {
                        store.jumpToChapter(chapterId)
                    } label: {
                        Label("跳至第 \(String(format: "%02d", chapterId)) 章精读", systemImage: "book.closed")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    .accessibilityLabel("跳转至第 \(chapterId) 章精读")
                }

                Spacer(minLength: 4)

                Button {
                    switchSection(to: .stepper)
                } label: {
                    Label("返回等式归约台", systemImage: "arrow.triangle.branch")
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - Selection & Cache Helpers

    private func switchSection(to section: LabSection) {
        guard section != activeSection else { return }
        searchQuery = ""
        if section == .cinema {
            showCompanionPlate = false
        }
        if reduceMotion {
            activeSection = section
        } else {
            withAnimation(EditorialMotion.quick) {
                activeSection = section
            }
        }
    }

    private func selectScenario(_ scenario: ReductionScenario) {
        isCompactCatalogPresented = false
        guard store.selectedReductionId != scenario.id else { return }
        if reduceMotion {
            store.selectedReductionId = scenario.id
        } else {
            withAnimation(EditorialMotion.quick) {
                store.selectedReductionId = scenario.id
            }
        }
    }

    private func selectCinemaItem(_ item: AnimationManifestItem) {
        isCompactCatalogPresented = false
        guard selectedCinemaId != item.id else { return }
        if reduceMotion {
            selectedCinemaId = item.id
        } else {
            withAnimation(EditorialMotion.quick) {
                selectedCinemaId = item.id
            }
        }
    }

    private func openInCinema(resourceName: String) {
        showCompanionPlate = false
        if let matched = lottieByResourceName[resourceName] {
            selectedCinemaId = matched.id
        }
        switchSection(to: .cinema)
    }

    private func ensureValidSelections() {
        if store.selectedReductionId == nil, let first = repository.reductionScenarios.first {
            store.selectedReductionId = first.id
        }
        if selectedCinemaId == nil {
            selectedCinemaId = repository.videoAnimations.first?.id ?? repository.lottieAnimations.first?.id
        }
    }

    private func rebuildCachesIfNeeded() {
        let scenarios = repository.reductionScenarios
        if indexedScenarios.count != scenarios.count {
            var builtList: [IndexedScenario] = []
            builtList.reserveCapacity(scenarios.count)
            var builtMap: [String: IndexedScenario] = [:]
            builtMap.reserveCapacity(scenarios.count)
            var counts: [ReductionScenarioCategory: Int] = [:]

            for scenario in scenarios {
                let totalSteps = scenario.variants.reduce(0) { $0 + $1.steps.count }
                let exprs = scenario.variants.map(\.expression).joined(separator: " ")
                let searchText = "\(scenario.num) \(scenario.title) \(scenario.shortTitle) \(scenario.enTitle) \(scenario.tagline) \(exprs)".lowercased()
                let category = Self.classifyScenario(scenario.id)
                counts[category, default: 0] += 1
                let entry = IndexedScenario(
                    scenario: scenario,
                    category: category,
                    relatedTypeclassId: Self.suggestedTypeclass(for: scenario.id),
                    tags: ["\(scenario.variants.count) 变体", "\(totalSteps) 步"],
                    searchText: searchText
                )
                builtList.append(entry)
                builtMap[scenario.id] = entry
            }

            indexedScenarios = builtList
            indexedScenariosById = builtMap
            categoryCounts = counts
        }

        let manifest = repository.animationsManifest
        if indexedCinemaItems.count != manifest.count {
            var lottieMap: [String: AnimationManifestItem] = [:]
            var cinemaList: [IndexedCinemaItem] = []
            cinemaList.reserveCapacity(manifest.count)

            for item in manifest {
                if item.isLottie {
                    lottieMap[item.resourceName] = item
                }
                let conceptsText = item.concepts.joined(separator: " ")
                let searchText = "\(item.title) \(item.subtitle) \(item.description) \(conceptsText)".lowercased()
                cinemaList.append(
                    IndexedCinemaItem(
                        item: item,
                        tags: [item.durationLabel, item.isVideo ? "Manim" : "Lottie"],
                        searchText: searchText
                    )
                )
            }
            lottieByResourceName = lottieMap
            indexedCinemaItems = cinemaList
        }
    }

    private func companionAnimationSpec(for scenario: ReductionScenario) -> CompanionLottieSpec {
        let resourceName = Self.companionResourceName(for: scenario.id)

        if let manifestItem = lottieByResourceName[resourceName] {
            return CompanionLottieSpec(
                resourceName: manifestItem.resourceName,
                title: manifestItem.title,
                subtitle: manifestItem.subtitle,
                concepts: manifestItem.concepts
            )
        }

        return CompanionLottieSpec(
            resourceName: resourceName,
            title: scenario.title,
            subtitle: scenario.enTitle,
            concepts: [scenario.shortTitle]
        )
    }

    private static func classifyScenario(_ id: String) -> ReductionScenarioCategory {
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

    private static func suggestedTypeclass(for id: String) -> String? {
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

    private static func companionResourceName(for id: String) -> String {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq", "infinite-fibs":
            return "lazy_thunk_sharing"
        case "fold-comparison", "foldr-infinite-any", "dlist-append":
            return "fold_reduction_flow"
        case "monad-desugar", "applicative-validation", "applicative-lift", "list-comprehension-desugar":
            return "functor_applicative_monad"
        case "adt-zipper":
            return "zipper_tree_focus"
        case "state-monad-threading":
            return "typeclass_constellation"
        case "currying-compose", "fix-combinator":
            return "lambda_masthead_pulse"
        default:
            return "lambda_masthead_pulse"
        }
    }
}

// MARK: - Lightweight Cached Catalog Models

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

private struct IndexedScenario: Identifiable {
    let scenario: ReductionScenario
    let category: ReductionScenarioCategory
    let relatedTypeclassId: String?
    let tags: [String]
    let searchText: String

    var id: String { scenario.id }
}

private struct ScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedScenario]

    var id: String { category.id }
}

private struct IndexedCinemaItem: Identifiable {
    let item: AnimationManifestItem
    let tags: [String]
    let searchText: String

    var id: String { item.id }
}

private struct CinemaGroup: Identifiable {
    let id: String
    let title: String
    let items: [IndexedCinemaItem]
}

private struct CompanionLottieSpec {
    let resourceName: String
    let title: String
    let subtitle: String
    let concepts: [String]
}

// MARK: - Static Leading Icon for Cinema Catalog Row

private struct CinemaCatalogLeadingIcon: View {
    let systemImage: String
    let isSelected: Bool
    let palette: EditorialPalette

    var body: some View {
        Image(systemName: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
            .frame(width: 26, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? palette.folio : palette.linen)
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Single-Stage Native AVKit Manim Video Player

private struct ManimVideoStageCard: View {
    let item: AnimationManifestItem
    let isWorkspaceActive: Bool
    let onJumpChapter: (Int) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var player: AVPlayer? = nil
    @State private var loadedResourceName: String? = nil
    @State private var clipMissing: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if let player {
                    VideoPlayer(player: player)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                        .accessibilityLabel("\(item.title) Manim 数学视频播放器")
                } else if clipMissing {
                    missingVideoPlaceholder
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.codeWell)
                            .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        ProgressView()
                            .tint(palette.codeAccent)
                    }
                }
            }

            if !item.concepts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(item.concepts, id: \.self) { concept in
                            EditorialBadge(concept, tone: .neutral)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                if let player {
                    Button {
                        player.seek(to: .zero)
                        player.play()
                    } label: {
                        Label("从头播放", systemImage: "gobackward")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .accessibilityLabel("从头重新播放 \(item.title)")
                }

                Spacer(minLength: 4)

                if let chapterId = item.relatedChapterId {
                    Button {
                        onJumpChapter(chapterId)
                    } label: {
                        Label("第 \(String(format: "%02d", chapterId)) 章", systemImage: "book.closed")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                    .accessibilityLabel("跳转至第 \(chapterId) 章精读")
                }
            }
        }
        .padding(18)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .onAppear {
            loadVideoIfNeeded(for: item.resourceName)
        }
        .onChange(of: item.resourceName) { _, newName in
            player?.pause()
            player = nil
            loadedResourceName = nil
            clipMissing = false
            loadVideoIfNeeded(for: newName)
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active {
                player?.pause()
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
            loadedResourceName = nil
        }
    }

    private var missingVideoPlaceholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "film.slash")
                .font(.title2)
                .foregroundStyle(palette.codeMuted)
            Text("未找到内嵌视频片段：\(item.resourceName).mp4")
                .font(EditorialFonts.codeCaption)
                .foregroundStyle(palette.codeInk)
            Text("请确认 Resources/Media 目录已随应用打包。")
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.codeMuted)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("视频片段 \(item.resourceName) 暂不可用")
    }

    private func loadVideoIfNeeded(for resourceName: String) {
        guard loadedResourceName != resourceName else { return }

        let baseName = resourceName.hasSuffix(".mp4")
            ? String(resourceName.dropLast(4))
            : resourceName

        let resolvedURL = Bundle.main.url(forResource: baseName, withExtension: "mp4", subdirectory: "Media")
            ?? Bundle.main.url(forResource: baseName, withExtension: "mp4", subdirectory: "Resources/Media")
            ?? Bundle.main.url(forResource: baseName, withExtension: "mp4")

        if let url = resolvedURL {
            player = AVPlayer(url: url)
            loadedResourceName = resourceName
            clipMissing = false
        } else {
            player = nil
            loadedResourceName = resourceName
            clipMissing = true
        }
    }
}
