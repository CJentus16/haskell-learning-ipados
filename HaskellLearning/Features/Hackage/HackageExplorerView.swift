import SwiftUI
import UIKit

// MARK: - Hackage Sidebar View (Unified Native iPadOS Sidebar)

public struct HackageSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    // Local search & filter state (keeps keystrokes from invalidating the root store)
    @State private var searchText: String = ""
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"

    // Cached search results (never recomputed synchronously inside body)
    @State private var curatedResults: [HackageSignature] = []
    @State private var indexSignatureResults: [HackageIndexSignature] = []
    @State private var indexSignatureTotalCount: Int = 0
    @State private var indexPackageResults: [HackageIndexPackage] = []
    @State private var indexPackageTotalCount: Int = 0
    @State private var isSearchingIndex: Bool = false

    private static let renderLimit = 100

    public init() {}

    private var scopeBinding: Binding<HackageBrowseScope> {
        Binding(
            get: { store.hackageScope },
            set: { store.hackageScope = $0 }
        )
    }

    private var searchPrompt: String {
        switch store.hackageScope {
        case .curated:
            return "搜索函数名、签名或模块"
        case .indexSignatures:
            return "搜索函数名或类型，如 (a -> b)"
        case .packages:
            return "搜索生态包名、简介或领域"
        }
    }

    private var sidebarSubtitle: String {
        switch store.hackageScope {
        case .curated:
            return "精选核心签名 · \(curatedResults.count) / \(repository.hackageSignatures.count)"
        case .indexSignatures:
            if !repository.isHackageIndexLoaded {
                return "正在载入 13,000+ 全量签名…"
            }
            return "全量 Hoogle 索引 · \(indexSignatureTotalCount) 项"
        case .packages:
            if !repository.isHackageIndexLoaded {
                return "正在载入 Hackage 生态包…"
            }
            return "热门生态包 · \(indexPackageTotalCount) 包"
        }
    }

    private var curatedCategoryOptions: [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部")
        ]
        for category in repository.hackageCuratedCategories {
            options.append(
                StudioSidebarFilterOption(id: category, title: HackageLabels.curatedCategory(category))
            )
        }
        return options
    }

    private var corePackageFilterOptions: [StudioSidebarFilterOption] {
        let fromDataset = repository.hackageIndex.corePackages.map(\.name)
        let names = fromDataset.isEmpty
            ? ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
            : Array(fromDataset.prefix(12))

        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部包")
        ]
        for name in names {
            options.append(StudioSidebarFilterOption(id: name, title: name))
        }
        return options
    }

    private var packageCategoryFilterOptions: [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部分类")
        ]
        for cat in (repository.hackageIndex.categories ?? []).prefix(12) {
            options.append(
                StudioSidebarFilterOption(id: cat.category, title: cat.category, count: cat.count)
            )
        }
        return options
    }

    private var searchTaskKey: String {
        "\(store.hackageScope.rawValue)|\(searchText)|\(selectedCuratedCategory)|\(selectedIndexPackage)|\(selectedIndexKind)|\(selectedPackageCategory)|\(repository.hackageSignatures.count)|\(repository.isHackageIndexLoaded)"
    }

    public var body: some View {
        List {
            // Unified native header & filter controls section
            Section {
                StudioSidebarHeader(subtitle: sidebarSubtitle) {
                    headerAccessory
                } controls: {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("索引范围", selection: scopeBinding) {
                            ForEach(HackageBrowseScope.allCases) { scope in
                                Text(scope.title).tag(scope)
                            }
                        }
                        .pickerStyle(.segmented)

                        contextualFilterStrip
                    }
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 6, trailing: 10))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            // Results section
            resultsSection
        }
        .studioSidebarStyle(title: "Hackage 速查")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: searchPrompt
        )
        .task {
            consumeIncomingStoreQueryIfNeeded()
            refreshCuratedResults(autoSelectFirst: store.selectedCuratedSignatureId == nil)
            await repository.loadHackageIndexIfNeeded()
        }
        .onChange(of: store.hackageSearchQuery) { _, _ in
            consumeIncomingStoreQueryIfNeeded()
        }
        .task(id: searchTaskKey) {
            await performDebouncedSearch()
        }
    }

    // MARK: - Header Accessory & Contextual Filters

    @ViewBuilder
    private var headerAccessory: some View {
        if repository.isLoadingHackageIndex || isSearchingIndex {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
        } else if store.hackageScope == .indexSignatures {
            Menu {
                ForEach(["ALL", "function", "typeclass", "data"], id: \.self) { kind in
                    Button {
                        selectedIndexKind = kind
                    } label: {
                        if selectedIndexKind == kind {
                            Label(kindLabel(kind), systemImage: "checkmark")
                        } else {
                            Text(kindLabel(kind))
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(kindLabel(selectedIndexKind))
                        .font(EditorialFonts.monoBadge)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(selectedIndexKind == "ALL" ? palette.mutedInk : palette.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(selectedIndexKind == "ALL" ? palette.linen : palette.accentTint)
                )
            }
            .accessibilityLabel("按符号种类筛选")
        }
    }

    @ViewBuilder
    private var contextualFilterStrip: some View {
        switch store.hackageScope {
        case .curated:
            StudioSidebarFilterStrip(
                options: curatedCategoryOptions,
                selection: $selectedCuratedCategory
            )
        case .indexSignatures:
            StudioSidebarFilterStrip(
                options: corePackageFilterOptions,
                selection: $selectedIndexPackage
            )
        case .packages:
            StudioSidebarFilterStrip(
                options: packageCategoryFilterOptions,
                selection: $selectedPackageCategory
            )
        }
    }

    // MARK: - Results Sections

    @ViewBuilder
    private var resultsSection: some View {
        switch store.hackageScope {
        case .curated:
            if curatedResults.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "books.vertical",
                        title: "未找到精选签名",
                        message: "可切换到「全量」索引检索 13,000+ 条签名，或清除筛选词。",
                        resetLabel: searchText.isEmpty ? "显示全部分类" : "转到全量索引"
                    ) {
                        if searchText.isEmpty {
                            selectedCuratedCategory = "ALL"
                        } else {
                            store.hackageScope = .indexSignatures
                        }
                    }
                }
            } else {
                Section {
                    ForEach(curatedResults) { sig in
                        let isSelected = activeCuratedId == sig.id
                        StudioSidebarRow(
                            title: sig.name,
                            subtitle: curatedSubtitle(for: sig),
                            isSelected: isSelected,
                            isMonospacedTitle: true,
                            action: {
                                store.selectedCuratedSignatureId = sig.id
                            },
                            trailing: {
                                if let lawCount = sig.laws?.count, lawCount > 0 {
                                    Text("\(lawCount) 定律")
                                        .font(EditorialFonts.monoBadge)
                                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                }
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        selectedCuratedCategory == "ALL"
                            ? "精选核心签名"
                            : HackageLabels.curatedCategory(selectedCuratedCategory),
                        countText: "\(curatedResults.count)"
                    )
                }
            }

        case .indexSignatures:
            if !repository.isHackageIndexLoaded {
                Section {
                    loadingRow("正在后台解码 Hackage 全量签名索引…")
                }
            } else if indexSignatureResults.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "magnifyingglass",
                        title: "未匹配到类型签名",
                        message: "尝试缩短关键词或重置包与种类筛选。",
                        resetLabel: "重置筛选"
                    ) {
                        searchText = ""
                        store.hackageSearchQuery = ""
                        selectedIndexPackage = "ALL"
                        selectedIndexKind = "ALL"
                    }
                }
            } else {
                Section {
                    ForEach(indexSignatureResults) { item in
                        let isSelected = activeIndexSignatureId == item.id
                        StudioSidebarRow(
                            title: item.symbolName,
                            subtitle: indexSignatureSubtitle(for: item),
                            isSelected: isSelected,
                            isMonospacedTitle: true,
                            action: {
                                store.selectedIndexSignature = item
                            },
                            trailing: {
                                Text(shortKindTag(item.kind))
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        indexSignatureTotalCount > Self.renderLimit
                            ? "前 \(Self.renderLimit) / \(indexSignatureTotalCount)"
                            : "全量签名结果",
                        countText: "\(indexSignatureResults.count)"
                    )
                }
            }

        case .packages:
            if !repository.isHackageIndexLoaded {
                Section {
                    loadingRow("正在后台解码 Hackage 热门包目录…")
                }
            } else if indexPackageResults.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "shippingbox",
                        title: "未找到匹配生态包",
                        message: "尝试更换关键词或切换全部分类。",
                        resetLabel: "重置筛选"
                    ) {
                        searchText = ""
                        store.hackageSearchQuery = ""
                        selectedPackageCategory = "ALL"
                    }
                }
            } else {
                Section {
                    ForEach(indexPackageResults) { pkg in
                        let isSelected = activeIndexPackageId == pkg.id
                        StudioSidebarRow(
                            title: pkg.name,
                            subtitle: pkg.synopsis.isEmpty ? pkg.category : pkg.synopsis,
                            isSelected: isSelected,
                            isMonospacedTitle: true,
                            action: {
                                store.selectedIndexPackage = pkg
                            },
                            trailing: {
                                Text("v\(pkg.version)")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        indexPackageTotalCount > Self.renderLimit
                            ? "前 \(Self.renderLimit) / \(indexPackageTotalCount)"
                            : "热门生态包",
                        countText: "\(indexPackageResults.count)"
                    )
                }
            }
        }
    }

    private func loadingRow(_ message: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    // MARK: - Selection Resolution Helpers

    private var activeCuratedId: String? {
        store.selectedCuratedSignatureId ?? curatedResults.first?.id
    }

    private var activeIndexSignatureId: String? {
        store.selectedIndexSignature?.id ?? indexSignatureResults.first?.id
    }

    private var activeIndexPackageId: String? {
        store.selectedIndexPackage?.id ?? indexPackageResults.first?.id
    }

    // MARK: - Off-Main-Thread Debounced Search (130ms, 13,336+ Signatures)

    private func consumeIncomingStoreQueryIfNeeded() {
        let incoming = store.hackageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !incoming.isEmpty else { return }

        // Support special package filter deep-link prefix `pkg:<name>` from Detail view
        if incoming.hasPrefix("pkg:") {
            let pkgName = String(incoming.dropFirst(4))
            selectedIndexPackage = pkgName
            selectedIndexKind = "ALL"
            searchText = ""
            store.hackageScope = .indexSignatures
            store.hackageSearchQuery = ""
            return
        }

        guard incoming != searchText else { return }
        searchText = incoming
        selectedCuratedCategory = "ALL"
        refreshCuratedResults(autoSelectFirst: true)
        if store.hackageScope == .curated && curatedResults.isEmpty {
            store.hackageScope = .indexSignatures
        }
    }

    private func performDebouncedSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        switch store.hackageScope {
        case .curated:
            refreshCuratedResults(autoSelectFirst: false)

        case .indexSignatures:
            guard repository.isHackageIndexLoaded else { return }
            isSearchingIndex = true
            let result = await repository.searchHackageSignatures(
                query: searchText,
                package: selectedIndexPackage,
                kind: selectedIndexKind,
                limit: Self.renderLimit
            )
            guard !Task.isCancelled else { return }
            indexSignatureResults = result.matches
            indexSignatureTotalCount = result.totalCount
            if let current = store.selectedIndexSignature {
                if !result.matches.isEmpty && !result.matches.contains(where: { $0.id == current.id }) {
                    store.selectedIndexSignature = result.matches.first
                }
            } else {
                store.selectedIndexSignature = result.matches.first
            }
            isSearchingIndex = false

        case .packages:
            guard repository.isHackageIndexLoaded else { return }
            isSearchingIndex = true
            let result = await repository.searchHackagePackages(
                query: searchText,
                category: selectedPackageCategory,
                limit: Self.renderLimit
            )
            guard !Task.isCancelled else { return }
            indexPackageResults = result.matches
            indexPackageTotalCount = result.totalCount
            if let current = store.selectedIndexPackage {
                if !result.matches.isEmpty && !result.matches.contains(where: { $0.id == current.id }) {
                    store.selectedIndexPackage = result.matches.first
                }
            } else {
                store.selectedIndexPackage = result.matches.first
            }
            isSearchingIndex = false
        }
    }

    private func refreshCuratedResults(autoSelectFirst: Bool) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = repository.hackageSignatures.filter { sig in
            if selectedCuratedCategory != "ALL" && sig.category != selectedCuratedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            if sig.name.lowercased().contains(query) { return true }
            if sig.module.lowercased().contains(query) { return true }
            if sig.signature.lowercased().contains(query) { return true }
            if sig.summary.lowercased().contains(query) { return true }
            if sig.category.lowercased().contains(query) { return true }
            return false
        }
        curatedResults = filtered
        if autoSelectFirst || store.selectedCuratedSignatureId == nil || !filtered.contains(where: { $0.id == store.selectedCuratedSignatureId }) {
            store.selectedCuratedSignatureId = filtered.first?.id
        }
    }

    // MARK: - Concise 1-Line Metadata Formatters

    private func curatedSubtitle(for sig: HackageSignature) -> String {
        if let complexity = sig.complexity, !complexity.isEmpty {
            let shortComplexity = HackageLabels.conciseComplexity(complexity)
            return "\(sig.module) · \(shortComplexity)"
        }
        return sig.module
    }

    private func indexSignatureSubtitle(for item: HackageIndexSignature) -> String {
        if item.typeSignature.isEmpty {
            return "\(item.packageName) · \(item.moduleName)"
        }
        return "\(item.packageName) · \(item.typeSignature)"
    }

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "ALL": return "全种类"
        case "function": return "function"
        case "typeclass": return "typeclass"
        case "data": return "data"
        default: return kind
        }
    }

    private func shortKindTag(_ kind: String) -> String {
        switch kind.lowercased() {
        case "function": return "fn"
        case "typeclass": return "class"
        case "data": return "data"
        default: return kind
        }
    }
}

// MARK: - Hackage Detail View (Apple Developer Documentation Grade)

public struct HackageDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.openURL) private var openURL

    @State private var copiedFeedback: Bool = false

    public init() {}

    private var selectedCurated: HackageSignature? {
        if let id = store.selectedCuratedSignatureId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return repository.hackageSignatures.first
    }

    private var selectedIndexSignature: HackageIndexSignature? {
        store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
    }

    private var selectedIndexPackage: HackageIndexPackage? {
        store.selectedIndexPackage ?? repository.hackageIndex.packages.first
    }

    private var toolbarCopyPayload: String? {
        switch store.hackageScope {
        case .curated:
            guard let sig = selectedCurated else { return nil }
            return HackageLabels.importStatement(module: sig.module, symbol: sig.name)
        case .indexSignatures:
            guard let item = selectedIndexSignature else { return nil }
            return HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
        case .packages:
            guard let pkg = selectedIndexPackage else { return nil }
            return "\(pkg.name) >= \(pkg.version)"
        }
    }

    private var toolbarCopyLabel: String {
        if copiedFeedback {
            return "已复制"
        }
        return store.hackageScope == .packages ? "复制依赖" : "复制 import"
    }

    private var toolbarWebURL: URL? {
        switch store.hackageScope {
        case .curated:
            return selectedCurated.flatMap { URL(string: $0.hackageUrl) }
        case .indexSignatures:
            return selectedIndexSignature.flatMap { URL(string: $0.hackageUrl) }
        case .packages:
            return selectedIndexPackage.flatMap { URL(string: $0.hackageUrl) }
        }
    }

    public var body: some View {
        Group {
            switch store.hackageScope {
            case .curated:
                if let sig = selectedCurated {
                    CuratedSignatureDocView(
                        signature: sig,
                        onExploreFullIndex: {
                            store.hackageSearchQuery = sig.name
                            store.hackageScope = .indexSignatures
                        }
                    )
                    .id(sig.id)
                } else {
                    emptyDetailView("从左侧目录选择任意签名以查看类型声明、语义与代数定律。")
                }

            case .indexSignatures:
                if let item = selectedIndexSignature {
                    IndexSignatureDocView(
                        item: item,
                        onFilterPackage: { pkgName in
                            store.hackageScope = .indexSignatures
                            store.hackageSearchQuery = "pkg:\(pkgName)"
                        }
                    )
                    .id(item.id)
                } else if !repository.isHackageIndexLoaded {
                    loadingDetailView("正在后台载入 Hackage 全量签名索引…")
                } else {
                    emptyDetailView("未找到匹配的签名记录。")
                }

            case .packages:
                if let pkg = selectedIndexPackage {
                    IndexPackageDocView(
                        package: pkg,
                        onBrowsePackageSignatures: { pkgName in
                            store.hackageScope = .indexSignatures
                            store.hackageSearchQuery = "pkg:\(pkgName)"
                        }
                    )
                    .id(pkg.id)
                } else if !repository.isHackageIndexLoaded {
                    loadingDetailView("正在后台载入 Hackage 热门生态包目录…")
                } else {
                    emptyDetailView("未找到匹配的 Hackage 生态包。")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let payload = toolbarCopyPayload {
                    Button {
                        copyToPasteboard(payload)
                    } label: {
                        Label(
                            toolbarCopyLabel,
                            systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .accessibilityLabel(toolbarCopyLabel)
                }

                if let url = toolbarWebURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Hackage 文档", systemImage: "safari")
                    }
                    .accessibilityLabel("在浏览器中打开 Hackage 文档")
                }
            }
        }
        .task {
            if store.hackageScope != .curated {
                await repository.loadHackageIndexIfNeeded()
            }
        }
    }

    private func copyToPasteboard(_ text: String) {
        UIPasteboard.general.string = text
        copiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                copiedFeedback = false
            }
        }
    }

    private func loadingDetailView(_ message: String) -> some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyDetailView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Hackage 参考手册", systemImage: "books.vertical")
        } description: {
            Text(message)
        }
        .foregroundStyle(palette.secondaryInk)
    }
}

// MARK: - Apple Developer Docs View: Curated Signature

private struct CuratedSignatureDocView: View {
    let signature: HackageSignature
    let onExploreFullIndex: () -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var importStatement: String {
        HackageLabels.importStatement(module: signature.module, symbol: signature.name)
    }

    private var metadataParts: [String] {
        var parts: [String] = [
            signature.module,
            HackageLabels.curatedCategory(signature.category)
        ]
        if let complexity = signature.complexity, !complexity.isEmpty {
            parts.append(complexity)
        }
        return parts
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Hero Documentation Header
                VStack(alignment: .leading, spacing: 14) {
                    Text("CURATED REFERENCE · \(HackageLabels.curatedCategory(signature.category))")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                        .tracking(0.6)

                    Text(signature.name)
                        .font(.system(size: horizontalSizeClass == .regular ? 36 : 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    // Middle-dot separated clean metadata line (zero pill soup)
                    Text(metadataParts.joined(separator: "  ·  "))
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4)

                    // Hero Monospaced Declaration Block
                    HeroDeclarationPlate(
                        declaration: signature.signature,
                        importLine: importStatement
                    )
                    .padding(.top, 4)
                }

                // Semantics & Intuition (open editorial prose on canvas)
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(
                        eyebrow: "SEMANTICS & INTUITION",
                        title: "语义与核心说明"
                    )

                    EditorialInlineText(
                        signature.summary,
                        font: EditorialFonts.leadProse,
                        color: palette.ink.opacity(0.92),
                        codePointSize: 16,
                        lineSpacing: 7
                    )
                    .textSelection(.enabled)
                }

                // Optional Idiomatic Example
                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(
                            eyebrow: "IDIOMATIC USAGE",
                            title: "地道用法示例"
                        )

                        CodePlateView(
                            title: "\(signature.name) 使用范式",
                            code: example
                        )
                    }
                }

                // Optional Engineering Pitfall
                if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    PitfallCalloutView(
                        title: "\(signature.name) 工程避坑",
                        body: pitfall
                    )
                }

                // Algebraic Laws
                if let laws = signature.laws, !laws.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        EditorialSectionHeader(
                            eyebrow: "ALGEBRAIC LAWS",
                            title: "代数定律（\(laws.count) 条）"
                        )

                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(laws) { law in
                                VStack(alignment: .leading, spacing: 10) {
                                    EditorialInlineText(
                                        law.name,
                                        font: EditorialFonts.cardTitle,
                                        color: palette.ink,
                                        codePointSize: 15,
                                        lineSpacing: 2,
                                        showCodeBackground: false
                                    )

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: palette.isDark))
                                            .font(EditorialFonts.codeInline)
                                            .foregroundStyle(palette.codeInk)
                                            .textSelection(.enabled)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(palette.codeWell)
                                    )

                                    EditorialInlineText(
                                        law.explanation,
                                        font: EditorialFonts.captionProse,
                                        color: palette.secondaryInk,
                                        codePointSize: 13.5,
                                        lineSpacing: 5
                                    )
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                                        .fill(palette.folio)
                                )
                            }
                        }
                    }
                }

                // Subtle Cross-Navigation Footer
                HairlineDivider()

                HStack {
                    Text("想查看同名的全部模块导出与变体？")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 8)

                    Button {
                        onExploreFullIndex()
                    } label: {
                        Label("在全量索引中检索 \(signature.name)", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 44 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

// MARK: - Apple Developer Docs View: Full Index Signature

private struct IndexSignatureDocView: View {
    let item: HackageIndexSignature
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("HACKAGE FULL INDEX · \(item.kind.uppercased())")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                        .tracking(0.6)

                    Text(item.symbolName)
                        .font(.system(size: horizontalSizeClass == .regular ? 34 : 26, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    Text("\(item.packageName)  ·  \(item.moduleName)  ·  \(item.kind)")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)

                    HeroDeclarationPlate(
                        declaration: fullSignature,
                        importLine: importStatement
                    )
                    .padding(.top, 4)
                }

                if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(
                            eyebrow: "HADDOCK SUMMARY",
                            title: "文档摘要"
                        )

                        EditorialInlineText(
                            doc,
                            font: EditorialFonts.leadProse,
                            color: palette.ink.opacity(0.92),
                            codePointSize: 15.5,
                            lineSpacing: 7
                        )
                        .textSelection(.enabled)
                    }
                }

                HairlineDivider()

                HStack {
                    Text("所属包：\(item.packageName)")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 8)

                    Button {
                        onFilterPackage(item.packageName)
                    } label: {
                        Label("筛选 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 44 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

// MARK: - Apple Developer Docs View: Ecosystem Package

private struct IndexPackageDocView: View {
    let package: HackageIndexPackage
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    private var metadataLine: String {
        var parts = ["v\(package.version)", package.category]
        if package.reverseDeps > 0 {
            parts.append("\(package.reverseDeps) 反向依赖")
        }
        parts.append(package.license.isEmpty ? "BSD / MIT" : package.license)
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("HACKAGE ECOSYSTEM · PACKAGE")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                        .tracking(0.6)

                    Text(package.name)
                        .font(.system(size: horizontalSizeClass == .regular ? 36 : 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    Text(metadataLine)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)

                    HStack(spacing: 10) {
                        Button {
                            onBrowsePackageSignatures(package.name)
                        } label: {
                            Label("浏览包内签名", systemImage: "function")
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    }
                    .padding(.top, 4)

                    HairlineDivider(structural: true)
                        .padding(.top, 6)
                }

                if !package.synopsis.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(
                            eyebrow: "SYNOPSIS",
                            title: "包简介"
                        )

                        EditorialInlineText(
                            package.synopsis,
                            font: EditorialFonts.leadProse,
                            color: palette.ink.opacity(0.92),
                            codePointSize: 16,
                            lineSpacing: 7
                        )
                        .textSelection(.enabled)
                    }
                }

                CodePlateView(
                    title: "Cabal 依赖声明",
                    code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                    languageLabel: "Cabal"
                )

                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(
                        eyebrow: "PACKAGE METADATA",
                        title: "包元信息"
                    )

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 14),
                            GridItem(.flexible(), spacing: 14)
                        ],
                        spacing: 14
                    ) {
                        metadataTile(label: "最新版本", value: "v\(package.version)")
                        metadataTile(label: "历史发布", value: "\(package.versionCount) 个版本")
                        metadataTile(label: "生态分类", value: package.category)
                        metadataTile(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
                    }
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 44 : 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func metadataTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
            Text(value)
                .font(EditorialFonts.captionProse)
                .fontWeight(.medium)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
    }
}

// MARK: - Apple Developer Docs Hero Declaration Plate

private struct HeroDeclarationPlate: View {
    let declaration: String
    let importLine: String

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didCopyDeclaration: Bool = false

    var body: some View {
        let highlighted = HaskellSyntaxHighlighter.highlight(declaration, onDarkWell: palette.isDark)

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(highlighted)
                        .font(.system(size: 16.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.vertical, 16)
                        .padding(.leading, 18)
                }

                Button {
                    copyDeclaration()
                } label: {
                    Image(systemName: didCopyDeclaration ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(didCopyDeclaration ? palette.verified : palette.codeMuted)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(didCopyDeclaration ? palette.verifiedTint : palette.canvas.opacity(palette.isDark ? 0.35 : 0.65))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .padding(.top, 10)
                .padding(.trailing, 12)
                .accessibilityLabel("复制类型签名")
            }

            HairlineDivider()

            HStack(spacing: 8) {
                Text("IMPORT")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.codeAccent)

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(importLine)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.codeMuted)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(palette.codeHeader.opacity(0.6))
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(declaration)
    }

    private func copyDeclaration() {
        UIPasteboard.general.string = declaration
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            didCopyDeclaration = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    didCopyDeclaration = false
                }
            }
        }
    }
}

// MARK: - Hackage Formatting Helpers

private enum HackageLabels {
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
        let primaryModule = module
            .split(separator: "/")
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? module
        let cleanedSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOperator = cleanedSymbol.first.map { !($0.isLetter || $0 == "_") } ?? false
        let formattedSymbol = isOperator && !cleanedSymbol.hasPrefix("(") ? "(\(cleanedSymbol))" : cleanedSymbol
        return "import \(primaryModule) (\(formattedSymbol))"
    }
}
