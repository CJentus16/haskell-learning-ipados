import AVFoundation
import AVKit
import SwiftUI

// MARK: - Reduction Lab Studio View

/// Adaptive iPadOS editorial studio combining:
/// 1. **等式归约步进实验台** — 8 Call-by-Need equational reduction scenarios paired with live custom Lottie plates and Chapter / H-99 deep links.
/// 2. **数学动效放映厅** — Interactive gallery of all 7 self-built ProMotion Lottie animations and 3 bundled Manim HD MP4 films via native `AVKit`.
public struct ReductionLabView: View {
    private enum LabSection: String, CaseIterable, Identifiable {
        case stepper
        case cinema

        var id: String { rawValue }

        var title: String {
            switch self {
            case .stepper: return "等式归约实验台"
            case .cinema: return "数学动效放映厅"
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
        case lottie
        case video

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部作品"
            case .lottie: return "Lottie 交互矢量"
            case .video: return "Manim 高清短片"
            }
        }
    }

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var activeSection: LabSection = .stepper
    @State private var cinemaFilter: CinemaFilter = .all

    public init() {}

    // MARK: - Derived Data

    private var scenarios: [ReductionScenario] {
        repository.reductionScenarios
    }

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return scenarios.first
    }

    private var lottieItems: [AnimationManifestItem] {
        repository.animationsManifest.filter { $0.isLottie }
    }

    private var videoItems: [AnimationManifestItem] {
        repository.animationsManifest.filter { $0.isVideo }
    }

    // MARK: - Body

    public var body: some View {
        VStack(spacing: 0) {
            studioTopBar
            HairlineDivider()

            Group {
                switch activeSection {
                case .stepper:
                    stepperStudioContent
                case .cinema:
                    cinemaGalleryContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            if store.selectedReductionId == nil, let first = scenarios.first {
                store.selectedReductionId = first.id
            }
        }
    }

    // MARK: - Top Studio Switcher Bar

    private var studioTopBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                studioTitleBlock
                Spacer(minLength: 12)
                sectionSegmentedControl
            }

            VStack(alignment: .leading, spacing: 12) {
                studioTitleBlock
                sectionSegmentedControl
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
        .padding(.vertical, 14)
        .background(palette.folio)
    }

    private var studioTitleBlock: some View {
        HStack(spacing: 12) {
            LottieAnimationView(
                name: "fold_reduction_flow",
                loopMode: .loop,
                speed: 0.75,
                isPlaying: !reduceMotion,
                isDarkTheme: palette.isDark
            )
            .frame(width: 44, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("EQUATIONAL REDUCTION & MOTION STUDIO")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                Text(activeSection == .stepper ? "等式归约步进实验台" : "数学动效放映厅")
                    .font(EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)
            }
        }
    }

    private var sectionSegmentedControl: some View {
        HStack(spacing: 6) {
            ForEach(LabSection.allCases) { section in
                let isSelected = activeSection == section
                Button {
                    if reduceMotion {
                        activeSection = section
                    } else {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            activeSection = section
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: section.systemImage)
                            .font(.caption.weight(.semibold))
                        Text(section.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(isSelected ? .semibold : .medium)
                        Text(section == .stepper ? "\(scenarios.count)" : "\(repository.animationsManifest.count)")
                            .font(EditorialFonts.monoBadge)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.white.opacity(0.22) : palette.linen)
                            )
                    }
                    .foregroundStyle(
                        isSelected
                            ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                            : palette.ink
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .fill(isSelected ? palette.accent : palette.canvas)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: 38)
                .hoverEffect(.highlight)
                .accessibilityLabel(section.title)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            }
        }
    }

    // MARK: - Section 1: Reduction Stepper Studio

    @ViewBuilder
    private var stepperStudioContent: some View {
        if scenarios.isEmpty {
            emptyDatasetState(
                icon: "arrow.triangle.branch",
                title: "正在载入等式归约场景",
                detail: "8 组 Call-by-Need、Fold 与 Monad 归约模型将很快准备就绪。"
            )
        } else if horizontalSizeClass == .regular {
            HStack(spacing: 0) {
                scenarioRailList
                    .frame(width: 280)
                    .background(palette.folio.opacity(0.75))

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 1)

                scenarioDetailScrollView
            }
        } else {
            VStack(spacing: 0) {
                compactScenarioChipStrip
                HairlineDivider()
                scenarioDetailScrollView
            }
        }
    }

    private var scenarioRailList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text("归约场景 · \(scenarios.count) 组")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.horizontal, 8)
                    .padding(.top, 4)

                ForEach(scenarios) { item in
                    let isSelected = activeScenario?.id == item.id
                    Button {
                        selectScenario(item)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(isSelected ? palette.accent : Color.clear)
                                .frame(width: 3)
                                .padding(.vertical, 2)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.num)
                                        .font(EditorialFonts.monoNumeral)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)

                                    Spacer(minLength: 4)

                                    Text("\(item.variants.count) 变体")
                                        .font(EditorialFonts.monoBadge)
                                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? palette.accentTint : palette.linen)
                                        )
                                }

                                Text(item.shortTitle)
                                    .font(EditorialFonts.captionProse)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .foregroundStyle(palette.ink)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)

                                Text(item.enTitle)
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                                .fill(isSelected ? palette.accentTint : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent.opacity(0.42) : palette.hairline.opacity(0.65),
                                    lineWidth: isSelected ? 1.2 : 0.75
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("场景 \(item.num)：\(item.title)，共 \(item.variants.count) 个变体")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .padding(12)
        }
    }

    private var compactScenarioChipStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(scenarios) { item in
                    let isSelected = activeScenario?.id == item.id
                    Button {
                        selectScenario(item)
                    } label: {
                        HStack(spacing: 6) {
                            Text(item.num)
                                .font(EditorialFonts.monoBadge)
                            Text(item.shortTitle)
                                .font(EditorialFonts.captionProse)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(
                            isSelected
                                ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                                : palette.ink
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(isSelected ? palette.accent : palette.folio)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 38)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("场景 \(item.num)：\(item.title)")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(palette.folio.opacity(0.85))
    }

    private var scenarioDetailScrollView: some View {
        ScrollView {
            if let scenario = activeScenario {
                VStack(alignment: .leading, spacing: 20) {
                    scenarioOverviewHeader(scenario)

                    ReductionStepperView(scenario: scenario, compact: false)

                    companionLottieSection(for: scenario)

                    relatedLinksSection(for: scenario)
                }
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private func scenarioOverviewHeader(_ scenario: ReductionScenario) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                EditorialBadge("场景 \(scenario.num)", tone: .accent, systemImage: "sparkles")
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

    private func companionLottieSection(for scenario: ReductionScenario) -> some View {
        let spec = companionAnimationSpec(for: scenario)

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "COMPANION MOTION PLATE",
                title: "配套交互矢量图板",
                subtitle: "与上方等式归约步骤对照观察，拖动时间轴可逐帧审视求值结构变化。"
            ) {
                Button {
                    activeSection = .cinema
                } label: {
                    Label("查看全部动效", systemImage: "film.stack")
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                .accessibilityLabel("前往数学动效放映厅查看全部 10 部动效与短片")
            }

            LottieInteractivePlateView(
                name: spec.resourceName,
                title: spec.title,
                subtitle: spec.subtitle,
                concepts: spec.concepts,
                isDarkTheme: palette.isDark
            )
        }
    }

    private func relatedLinksSection(for scenario: ReductionScenario) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "CURRICULUM & PRACTICE LINKS",
                title: "延伸精读与 H-99 实战关联",
                subtitle: "把等式归约直觉直接带回对应章节讲解与经典习题。"
            )

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    relatedChapterCard(scenario)
                    relatedH99Card(scenario)
                }

                VStack(alignment: .leading, spacing: 12) {
                    relatedChapterCard(scenario)
                    relatedH99Card(scenario)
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

    private func relatedH99Card(_ scenario: ReductionScenario) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "terminal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text("关联 H-99 练习题")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)
            }

            if scenario.relatedH99Ids.isEmpty {
                Text("当前场景侧重概念推导，可前往 H-99 自由探索。")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(scenario.relatedH99Ids, id: \.self) { problemId in
                        let problem = repository.h99Problem(id: problemId)
                        Button {
                            store.jumpToH99(problemId)
                        } label: {
                            HStack(spacing: 8) {
                                Text(problem?.displayNumber ?? "P\(problemId)")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                                Text(problem?.zhSummary ?? problem?.title ?? "H-99 Problem #\(problemId)")
                                    .font(EditorialFonts.captionProse)
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.mutedInk)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(palette.canvas.opacity(palette.isDark ? 0.55 : 0.7), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("前往 H-99 题 \(problem?.displayNumber ?? problemId)：\(problem?.zhSummary ?? "")")
                    }
                }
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

    // MARK: - Section 2: Lottie & Manim Cinema Gallery

    private var cinemaGalleryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                cinemaFilterBar

                if cinemaFilter == .all || cinemaFilter == .video {
                    manimFilmsSection
                }

                if cinemaFilter == .all || cinemaFilter == .lottie {
                    lottieGallerySection
                }
            }
            .frame(maxWidth: 1080, alignment: .leading)
            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var cinemaFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(CinemaFilter.allCases) { filter in
                let isSelected = cinemaFilter == filter
                let count: Int = {
                    switch filter {
                    case .all: return repository.animationsManifest.count
                    case .lottie: return lottieItems.count
                    case .video: return videoItems.count
                    }
                }()

                Button {
                    if reduceMotion {
                        cinemaFilter = filter
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            cinemaFilter = filter
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(filter.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(isSelected ? .semibold : .medium)
                        Text("\(count)")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(
                                isSelected
                                    ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                                    : palette.mutedInk
                            )
                    }
                    .foregroundStyle(
                        isSelected
                            ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                            : palette.ink
                    )
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(isSelected ? palette.accent : palette.folio)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: 38)
                .hoverEffect(.highlight)
                .accessibilityLabel("筛选 \(filter.title)，共 \(count) 项")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            }

            Spacer(minLength: 0)
        }
    }

    private var manimFilmsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(
                eyebrow: "MANIM HD FILMS · AVKIT NATIVE",
                title: "Manim 数学高清短片（\(videoItems.count) 部）",
                subtitle: "由 Manim 渲染并随包内嵌的高清视频短片，支持原生 iPadOS 播放控制、全屏与画中画。"
            )

            if videoItems.isEmpty {
                emptyDatasetState(
                    icon: "film",
                    title: "暂无 Manim 短片条目",
                    detail: "请检查 animations_manifest.json 中的视频清单。"
                )
            } else {
                let columns: [GridItem] = horizontalSizeClass == .regular
                    ? [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
                    : [GridItem(.flexible())]

                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(videoItems) { item in
                        ManimVideoPlateCard(
                            item: item,
                            onJumpChapter: { chapterId in
                                store.jumpToChapter(chapterId)
                            }
                        )
                    }
                }
            }
        }
    }

    private var lottieGallerySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(
                eyebrow: "PROMOTION VECTOR LOTTIE ENGINE",
                title: "自研交互矢量动效（\(lottieItems.count) 组）",
                subtitle: "零第三方依赖、原生 SwiftUI Canvas + TimelineView 驱动，支持 120Hz ProMotion、拖拽逐帧审视与倍速调节。"
            )

            if lottieItems.isEmpty {
                emptyDatasetState(
                    icon: "sparkles.tv",
                    title: "暂无 Lottie 矢量动效",
                    detail: "请检查 Resources/Lottie 目录及 animations_manifest.json。"
                )
            } else {
                let columns: [GridItem] = horizontalSizeClass == .regular
                    ? [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
                    : [GridItem(.flexible())]

                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(lottieItems) { item in
                        VStack(alignment: .leading, spacing: 10) {
                            LottieInteractivePlateView(
                                name: item.resourceName,
                                title: item.title,
                                subtitle: item.subtitle,
                                concepts: item.concepts,
                                isDarkTheme: palette.isDark
                            )

                            VStack(alignment: .leading, spacing: 8) {
                                Text(item.description)
                                    .font(EditorialFonts.captionProse)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)

                                HStack {
                                    EditorialBadge("时长 \(item.durationLabel)", tone: .neutral, systemImage: "clock")

                                    Spacer()

                                    if let chapterId = item.relatedChapterId {
                                        Button {
                                            store.jumpToChapter(chapterId)
                                        } label: {
                                            Label("第 \(String(format: "%02d", chapterId)) 章", systemImage: "book.closed")
                                        }
                                        .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                                        .accessibilityLabel("前往第 \(chapterId) 章精读")
                                    }
                                }
                            }
                            .padding(.horizontal, 6)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func selectScenario(_ scenario: ReductionScenario) {
        if reduceMotion {
            store.selectedReductionId = scenario.id
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                store.selectedReductionId = scenario.id
            }
        }
    }

    private func companionAnimationSpec(for scenario: ReductionScenario) -> CompanionLottieSpec {
        let resourceName: String
        switch scenario.id {
        case "lazy-sharing":
            resourceName = "lazy_thunk_sharing"
        case "fold-comparison":
            resourceName = "fold_reduction_flow"
        case "monad-desugar", "applicative-validation":
            resourceName = "functor_applicative_monad"
        case "adt-zipper":
            resourceName = "zipper_tree_focus"
        case "state-monad-threading":
            resourceName = "typeclass_constellation"
        case "currying-compose", "infinite-fibs":
            resourceName = "lambda_masthead_pulse"
        default:
            resourceName = "lambda_masthead_pulse"
        }

        if let manifestItem = repository.animationsManifest.first(where: { $0.isLottie && $0.resourceName == resourceName }) {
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

    private func emptyDatasetState(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
            Text(title)
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)
            Text(detail)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }
}

private struct CompanionLottieSpec {
    let resourceName: String
    let title: String
    let subtitle: String
    let concepts: [String]
}

// MARK: - Native AVKit Manim Video Plate Card

private struct ManimVideoPlateCard: View {
    let item: AnimationManifestItem
    let onJumpChapter: (Int) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var player: AVPlayer? = nil
    @State private var clipMissing: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(EditorialFonts.cardTitle)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)

                    Text(item.subtitle)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 6)

                EditorialBadge(item.durationLabel, tone: .accent, systemImage: "film")
            }

            // Native AVKit Video Stage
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

            Text(item.description)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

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
                        Label("跳至第 \(String(format: "%02d", chapterId)) 章", systemImage: "book.closed")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                    .accessibilityLabel("跳转至第 \(chapterId) 章精读")
                }
            }
        }
        .padding(18)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .onAppear {
            loadVideoIfNeeded()
        }
        .onDisappear {
            player?.pause()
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

    private func loadVideoIfNeeded() {
        guard player == nil, !clipMissing else { return }

        let baseName = item.resourceName.hasSuffix(".mp4")
            ? String(item.resourceName.dropLast(4))
            : item.resourceName

        let resolvedURL = Bundle.main.url(forResource: baseName, withExtension: "mp4", subdirectory: "Media")
            ?? Bundle.main.url(forResource: baseName, withExtension: "mp4", subdirectory: "Resources/Media")
            ?? Bundle.main.url(forResource: baseName, withExtension: "mp4")

        if let url = resolvedURL {
            player = AVPlayer(url: url)
        } else {
            clipMissing = true
        }
    }
}
