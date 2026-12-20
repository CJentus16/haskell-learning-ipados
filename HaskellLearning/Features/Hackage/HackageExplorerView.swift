import SwiftUI
import UIKit

// MARK: - Hackage Catalog Scope

private enum HackageCatalogScope: String, CaseIterable, Identifiable {
    case curated
    case signatures
    case packages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .curated: return "精选签名"
        case .signatures: return "全量签名"
        case .packages: return "热门包"
        }
    }

    var systemImage: String {
        switch self {
        case .curated: return "sparkles"
        case .signatures: return "function"
        case .packages: return "shippingbox"
        }
    }
}

// MARK: - Hackage Explorer View

public struct HackageExplorerView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    // Catalog filter & search state (local to prevent store invalidations on every keystroke)
    @State private var scopeId: String = HackageCatalogScope.curated.rawValue
    @State private var searchText: String = ""
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"
    @State private var isCompactCatalogPresented: Bool = false

    // Cached search results (never computed synchronously in body)
    @State private var curatedResults: [HackageSignature] = []
    @State private var indexSignatureResults: [HackageIndexSignature] = []
    @State private var indexSignatureTotalCount: Int = 0
    @State private var indexPackageResults: [HackageIndexPackage] = []
    @State private var indexPackageTotalCount: Int = 0
    @State private var isSearchingIndex: Bool = false

    // Active detail selections
    @State private var selectedCuratedId: String? = nil
    @State private var selectedIndexSignatureId: String? = nil
    @State private var selectedIndexPackageId: String? = nil

    private static let renderLimit = 100

    public init() {}

    private var activeScope: HackageCatalogScope {
        HackageCatalogScope(rawValue: scopeId) ?? .curated
    }

    private var selectedCuratedItem: HackageSignature? {
        if let id = selectedCuratedId,
           let matched = curatedResults.first(where: { $0.id == id }) {
            return matched
        }
        if let id = selectedCuratedId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return curatedResults.first ?? repository.hackageSignatures.first
    }

    private var selectedIndexSignatureItem: HackageIndexSignature? {
        if let id = selectedIndexSignatureId,
           let matched = indexSignatureResults.first(where: { $0.id == id }) {
            return matched
        }
        return indexSignatureResults.first
    }

    private var selectedIndexPackageItem: HackageIndexPackage? {
        if let id = selectedIndexPackageId,
           let matched = indexPackageResults.first(where: { $0.id == id }) {
            return matched
        }
        return indexPackageResults.first
    }

    private var compactSelectionTitle: String? {
        switch activeScope {
        case .curated:
            return selectedCuratedItem?.name
        case .signatures:
            return selectedIndexSignatureItem?.symbolName
        case .packages:
            return selectedIndexPackageItem?.name
        }
    }

    private var scopeOptions: [EditorialCatalogFilterOption] {
        [
            EditorialCatalogFilterOption(
                id: HackageCatalogScope.curated.rawValue,
                title: HackageCatalogScope.curated.title,
                count: repository.hackageSignatures.count,
                systemImage: HackageCatalogScope.curated.systemImage
            ),
            EditorialCatalogFilterOption(
                id: HackageCatalogScope.signatures.rawValue,
                title: HackageCatalogScope.signatures.title,
                count: repository.isHackageIndexLoaded ? repository.hackageIndex.signatures.count : nil,
                systemImage: HackageCatalogScope.signatures.systemImage
            ),
            EditorialCatalogFilterOption(
                id: HackageCatalogScope.packages.rawValue,
                title: HackageCatalogScope.packages.title,
                count: repository.isHackageIndexLoaded ? repository.hackageIndex.packages.count : nil,
                systemImage: HackageCatalogScope.packages.systemImage
            )
        ]
    }

    private var curatedCategoryOptions: [EditorialCatalogFilterOption] {
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: "ALL", title: "全部分类")
        ]
        for category in repository.hackageCuratedCategories {
            options.append(
                EditorialCatalogFilterOption(id: category, title: curatedCategoryLabel(category))
            )
        }
        return options
    }

    private var corePackageFilterOptions: [EditorialCatalogFilterOption] {
        let names: [String]
        let fromDataset = repository.hackageIndex.corePackages.map(\.name)
        if !fromDataset.isEmpty {
            names = Array(fromDataset.prefix(12))
        } else {
            names = ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
        }
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: "ALL", title: "全部包")
        ]
        for name in names {
            options.append(EditorialCatalogFilterOption(id: name, title: name))
        }
        return options
    }

    private var kindFilterOptions: [EditorialCatalogFilterOption] {
        [
            EditorialCatalogFilterOption(id: "ALL", title: "全种类"),
            EditorialCatalogFilterOption(id: "function", title: "function"),
            EditorialCatalogFilterOption(id: "typeclass", title: "typeclass"),
            EditorialCatalogFilterOption(id: "data", title: "data")
        ]
    }

    private var packageCategoryFilterOptions: [EditorialCatalogFilterOption] {
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: "ALL", title: "全部分类")
        ]
        for cat in (repository.hackageIndex.categories ?? []).prefix(12) {
            options.append(
                EditorialCatalogFilterOption(id: cat.category, title: cat.category, count: cat.count)
            )
        }
        return options
    }

    private var searchTaskKey: String {
        "\(scopeId)|\(searchText)|\(selectedCuratedCategory)|\(selectedIndexPackage)|\(selectedIndexKind)|\(selectedPackageCategory)|\(repository.hackageSignatures.count)|\(repository.isHackageIndexLoaded)"
    }

    public var body: some View {
        EditorialCatalogLayout(
            compactTitle: "Hackage 目录",
            compactSelectionTitle: compactSelectionTitle,
            isCompactCatalogPresented: $isCompactCatalogPresented
        ) {
            catalogSidebar
        } detail: {
            detailPane
        }
        .task {
            if !store.hackageSearchQuery.isEmpty && searchText != store.hackageSearchQuery {
                searchText = store.hackageSearchQuery
            }
            refreshCuratedResults(autoSelectFirst: selectedCuratedId == nil)
            await repository.loadHackageIndexIfNeeded()
        }
        .onChange(of: store.hackageSearchQuery) { _, incoming in
            let trimmed = incoming.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != searchText else { return }
            searchText = trimmed
            selectedCuratedCategory = "ALL"
            refreshCuratedResults(autoSelectFirst: true)
            if !curatedResults.isEmpty {
                scopeId = HackageCatalogScope.curated.rawValue
                selectedCuratedId = curatedResults.first?.id
            } else {
                scopeId = HackageCatalogScope.signatures.rawValue
            }
        }
        .task(id: searchTaskKey) {
            await performDebouncedSearch()
        }
    }

    // MARK: - Unified Catalog Sidebar

    private var catalogSidebar: some View {
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "HACKAGE · HOOGLE INDEX",
                title: "Hackage 速查目录",
                subtitle: catalogSubtitle
            ) {
                if repository.isLoadingHackageIndex || isSearchingIndex {
                    ProgressView()
                        .controlSize(.small)
                        .tint(palette.accent)
                } else {
                    EditorialBadge(activeMatchBadge, tone: .accent)
                }
            } controls: {
                VStack(spacing: 8) {
                    EditorialCatalogFilterStrip(
                        options: scopeOptions,
                        selection: $scopeId
                    )

                    EditorialCatalogSearchBar(
                        text: $searchText,
                        placeholder: searchPlaceholder
                    )

                    contextualFilterControls
                }
            }

            HairlineDivider()

            catalogListBody
        }
        .background(palette.folio)
    }

    private var catalogSubtitle: String {
        switch activeScope {
        case .curated:
            return "Base & 现代生态核心签名、复杂度与代数定律"
        case .signatures:
            return repository.isHackageIndexLoaded
                ? "\(repository.hackageIndex.signatures.count) 条 Hoogle 风格类型签名"
                : "正在载入全量签名索引…"
        case .packages:
            return repository.isHackageIndexLoaded
                ? "\(repository.hackageIndex.packages.count) 个 Hackage 热门生态包"
                : "正在载入热门包目录…"
        }
    }

    private var activeMatchBadge: String {
        switch activeScope {
        case .curated:
            return "\(curatedResults.count) 条"
        case .signatures:
            return "\(indexSignatureTotalCount) 条"
        case .packages:
            return "\(indexPackageTotalCount) 包"
        }
    }

    private var searchPlaceholder: String {
        switch activeScope {
        case .curated:
            return "搜索函数名、签名、模块或定律…"
        case .signatures:
            return "搜索函数名或类型签名，如 (a -> b)…"
        case .packages:
            return "搜索包名、简介或领域分类…"
        }
    }

    @ViewBuilder
    private var contextualFilterControls: some View {
        switch activeScope {
        case .curated:
            EditorialCatalogFilterStrip(
                options: curatedCategoryOptions,
                selection: $selectedCuratedCategory
            )
        case .signatures:
            VStack(spacing: 6) {
                EditorialCatalogFilterStrip(
                    options: corePackageFilterOptions,
                    selection: $selectedIndexPackage
                )
                EditorialCatalogFilterStrip(
                    options: kindFilterOptions,
                    selection: $selectedIndexKind
                )
            }
        case .packages:
            EditorialCatalogFilterStrip(
                options: packageCategoryFilterOptions,
                selection: $selectedPackageCategory
            )
        }
    }

    @ViewBuilder
    private var catalogListBody: some View {
        switch activeScope {
        case .curated:
            if curatedResults.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "books.vertical",
                    title: "未找到精选签名",
                    message: "尝试切换全量索引检索或清除筛选词。",
                    resetLabel: searchText.isEmpty ? "重置分类" : "转到全量签名搜索"
                ) {
                    if searchText.isEmpty {
                        selectedCuratedCategory = "ALL"
                    } else {
                        scopeId = HackageCatalogScope.signatures.rawValue
                    }
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        EditorialCatalogSectionHeader(
                            selectedCuratedCategory == "ALL" ? "精选核心签名" : curatedCategoryLabel(selectedCuratedCategory),
                            countText: "\(curatedResults.count) 项"
                        )

                        ForEach(curatedResults) { sig in
                            let isSelected = selectedCuratedItem?.id == sig.id
                            EditorialCatalogRow(
                                title: sig.name,
                                subtitle: sig.summary,
                                tags: curatedTags(for: sig),
                                isSelected: isSelected,
                                isMonospacedTitle: true,
                                action: {
                                    selectedCuratedId = sig.id
                                    isCompactCatalogPresented = false
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }

        case .signatures:
            if !repository.isHackageIndexLoaded {
                loadingCatalogState("正在后台解码 Hackage 全量签名索引…")
            } else if indexSignatureResults.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "magnifyingglass",
                    title: "未匹配到类型签名",
                    message: "尝试缩短关键词或清除包与种类筛选。",
                    resetLabel: "重置筛选"
                ) {
                    searchText = ""
                    selectedIndexPackage = "ALL"
                    selectedIndexKind = "ALL"
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        EditorialCatalogSectionHeader(
                            indexSignatureTotalCount > Self.renderLimit
                                ? "匹配前 \(Self.renderLimit) / \(indexSignatureTotalCount)"
                                : "全量签名结果",
                            countText: "\(indexSignatureResults.count) 项"
                        )

                        ForEach(indexSignatureResults) { item in
                            let isSelected = selectedIndexSignatureItem?.id == item.id
                            EditorialCatalogRow(
                                title: item.symbolName,
                                subtitle: item.typeSignature.isEmpty ? item.moduleName : item.typeSignature,
                                tags: [item.packageName, item.kind],
                                isSelected: isSelected,
                                isMonospacedTitle: true,
                                action: {
                                    selectedIndexSignatureId = item.id
                                    isCompactCatalogPresented = false
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }

        case .packages:
            if !repository.isHackageIndexLoaded {
                loadingCatalogState("正在后台解码 Hackage 热门包目录…")
            } else if indexPackageResults.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "shippingbox",
                    title: "未找到匹配包",
                    message: "尝试更换关键词或切换全部分类。",
                    resetLabel: "重置筛选"
                ) {
                    searchText = ""
                    selectedPackageCategory = "ALL"
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        EditorialCatalogSectionHeader(
                            indexPackageTotalCount > Self.renderLimit
                                ? "展示前 \(Self.renderLimit) / \(indexPackageTotalCount)"
                                : "热门生态包",
                            countText: "\(indexPackageResults.count) 包"
                        )

                        ForEach(indexPackageResults) { pkg in
                            let isSelected = selectedIndexPackageItem?.id == pkg.id
                            EditorialCatalogRow(
                                title: pkg.name,
                                subtitle: pkg.synopsis,
                                tags: packageTags(for: pkg),
                                isSelected: isSelected,
                                isMonospacedTitle: true,
                                action: {
                                    selectedIndexPackageId = pkg.id
                                    isCompactCatalogPresented = false
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func loadingCatalogState(_ text: String) -> some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(palette.accent)
            Text(text)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Detail Canvas

    @ViewBuilder
    private var detailPane: some View {
        switch activeScope {
        case .curated:
            if let item = selectedCuratedItem {
                CuratedSignatureDetailView(
                    signature: item,
                    categoryLabel: curatedCategoryLabel(item.category),
                    onOpenURL: { openURL($0) },
                    onExploreFullIndex: {
                        searchText = item.name
                        scopeId = HackageCatalogScope.signatures.rawValue
                    }
                )
                .id(item.id)
            } else {
                emptyDetailPlaceholder("从左侧目录选择任意签名以查看类型、定律与用法。")
            }

        case .signatures:
            if let item = selectedIndexSignatureItem {
                IndexSignatureDetailView(
                    item: item,
                    onOpenURL: { openURL($0) },
                    onFilterPackage: { pkgName in
                        selectedIndexPackage = pkgName
                        searchText = ""
                    }
                )
                .id(item.id)
            } else if !repository.isHackageIndexLoaded {
                loadingCatalogState("正在后台载入 Hackage 全量索引…")
            } else {
                emptyDetailPlaceholder("未找到匹配的签名记录。")
            }

        case .packages:
            if let pkg = selectedIndexPackageItem {
                IndexPackageDetailView(
                    package: pkg,
                    onOpenURL: { openURL($0) },
                    onBrowsePackageSignatures: { pkgName in
                        selectedIndexPackage = pkgName
                        selectedIndexKind = "ALL"
                        searchText = ""
                        scopeId = HackageCatalogScope.signatures.rawValue
                    }
                )
                .id(pkg.id)
            } else if !repository.isHackageIndexLoaded {
                loadingCatalogState("正在后台载入 Hackage 热门包目录…")
            } else {
                emptyDetailPlaceholder("未找到匹配的 Hackage 包。")
            }
        }
    }

    private func emptyDetailPlaceholder(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "books.vertical")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
            Text(message)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Off-Main-Thread Debounced Search

    private func performDebouncedSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        switch activeScope {
        case .curated:
            refreshCuratedResults(autoSelectFirst: false)

        case .signatures:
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
            if selectedIndexSignatureId == nil || !result.matches.contains(where: { $0.id == selectedIndexSignatureId }) {
                selectedIndexSignatureId = result.matches.first?.id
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
            if selectedIndexPackageId == nil || !result.matches.contains(where: { $0.id == selectedIndexPackageId }) {
                selectedIndexPackageId = result.matches.first?.id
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
        if autoSelectFirst || selectedCuratedId == nil || !filtered.contains(where: { $0.id == selectedCuratedId }) {
            selectedCuratedId = filtered.first?.id
        }
    }

    private func curatedTags(for sig: HackageSignature) -> [String] {
        var tags: [String] = [sig.module]
        if let laws = sig.laws, !laws.isEmpty {
            tags.append("\(laws.count) 定律")
        }
        if let complexity = sig.complexity, !complexity.isEmpty {
            tags.append(complexity)
        }
        return tags
    }

    private func packageTags(for pkg: HackageIndexPackage) -> [String] {
        var tags = ["v\(pkg.version)", pkg.category]
        if pkg.reverseDeps > 0 {
            tags.append("\(pkg.reverseDeps) 依赖")
        }
        return tags
    }

    private func curatedCategoryLabel(_ raw: String) -> String {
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
}

// MARK: - Isolated Detail View: Curated Signature

private struct CuratedSignatureDetailView: View {
    let signature: HackageSignature
    let categoryLabel: String
    let onOpenURL: (URL) -> Void
    let onExploreFullIndex: () -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var copiedImport: Bool = false

    private var importStatement: String {
        let symbol = signature.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOperator = symbol.first.map { !($0.isLetter || $0 == "_") } ?? false
        let formattedSymbol = isOperator && !symbol.hasPrefix("(") ? "(\(symbol))" : symbol
        return "import \(signature.module) (\(formattedSymbol))"
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    Text("CURATED HACKAGE REFERENCE")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)

                    Text(signature.name)
                        .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        EditorialBadge(signature.module, tone: .accent)
                        EditorialBadge(categoryLabel, tone: .neutral)
                        if let complexity = signature.complexity, !complexity.isEmpty {
                            EditorialBadge(complexity, tone: .verified, systemImage: "gauge.medium")
                        }
                    }

                    // Quick Action Strip
                    HStack(spacing: 10) {
                        Button {
                            copyImport()
                        } label: {
                            Label(
                                copiedImport ? "已复制 import" : "复制 import 语句",
                                systemImage: copiedImport ? "checkmark" : "doc.on.doc"
                            )
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                        if let url = URL(string: signature.hackageUrl) {
                            Button {
                                onOpenURL(url)
                            } label: {
                                Label("Hackage 文档", systemImage: "safari")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        }

                        Button {
                            onExploreFullIndex()
                        } label: {
                            Label("全量索引", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                    }

                    HairlineDivider(structural: true)
                }

                // Type Signature Code Plate
                CodePlateView(
                    title: "\(signature.module) · 类型签名",
                    code: signature.signature,
                    description: importStatement
                )

                // Editorial Summary
                VStack(alignment: .leading, spacing: 8) {
                    EditorialSectionHeader(
                        eyebrow: "SEMANTICS & INTUITION",
                        title: "语义与核心说明"
                    )

                    Text(signature.summary)
                        .font(EditorialFonts.bodyProse)
                        .foregroundStyle(palette.ink.opacity(0.92))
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

                // Optional Idiomatic Example
                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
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

                // Optional Pitfall Note
                if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    PitfallCalloutView(
                        title: "\(signature.name) 工程避坑",
                        body: pitfall
                    )
                }

                // Algebraic Laws
                if let laws = signature.laws, !laws.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(
                            eyebrow: "ALGEBRAIC LAWS",
                            title: "代数定律（\(laws.count) 条）"
                        )

                        ForEach(laws) { law in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(law.name)
                                    .font(EditorialFonts.cardTitle)
                                    .foregroundStyle(palette.ink)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: true))
                                        .font(EditorialFonts.codeInline)
                                        .textSelection(.enabled)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                Text(law.explanation)
                                    .font(EditorialFonts.captionProse)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(4)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 1)
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func copyImport() {
        UIPasteboard.general.string = importStatement
        copiedImport = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run { copiedImport = false }
        }
    }
}

// MARK: - Isolated Detail View: Full Index Signature

private struct IndexSignatureDetailView: View {
    let item: HackageIndexSignature
    let onOpenURL: (URL) -> Void
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var copiedImport: Bool = false

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        let symbol = item.symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOperator = symbol.first.map { !($0.isLetter || $0 == "_") } ?? false
        let formattedSymbol = isOperator && !symbol.hasPrefix("(") ? "(\(symbol))" : symbol
        return "import \(item.moduleName) (\(formattedSymbol))"
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HACKAGE FULL INDEX · SIGNATURE")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)

                    Text(item.symbolName)
                        .font(.system(.title, design: .monospaced).weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        EditorialBadge(item.packageName, tone: .accent, systemImage: "shippingbox")
                        EditorialBadge(item.moduleName, tone: .neutral)
                        EditorialBadge(item.kind, tone: .neutral)
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = importStatement
                            copiedImport = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                await MainActor.run { copiedImport = false }
                            }
                        } label: {
                            Label(copiedImport ? "已复制 import" : "复制 import", systemImage: copiedImport ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                        Button {
                            onFilterPackage(item.packageName)
                        } label: {
                            Label("查看 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                        if let url = URL(string: item.hackageUrl) {
                            Button {
                                onOpenURL(url)
                            } label: {
                                Label("Haddock 文档", systemImage: "safari")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        }
                    }

                    HairlineDivider(structural: true)
                }

                CodePlateView(
                    title: "\(item.moduleName) · 声明",
                    code: fullSignature,
                    description: importStatement
                )

                if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        EditorialSectionHeader(
                            eyebrow: "HADDOCK SUMMARY",
                            title: "文档摘要"
                        )

                        Text(doc)
                            .font(EditorialFonts.bodyProse)
                            .foregroundStyle(palette.ink.opacity(0.92))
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
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

// MARK: - Isolated Detail View: Full Index Package

private struct IndexPackageDetailView: View {
    let package: HackageIndexPackage
    let onOpenURL: (URL) -> Void
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var copiedDep: Bool = false

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HACKAGE ECOSYSTEM · PACKAGE")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)

                    Text(package.name)
                        .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        EditorialBadge("v\(package.version)", tone: .accent)
                        EditorialBadge(package.category, tone: .neutral)
                        if package.reverseDeps > 0 {
                            EditorialBadge("\(package.reverseDeps) 被依赖", tone: .verified)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            onBrowsePackageSignatures(package.name)
                        } label: {
                            Label("浏览包内签名", systemImage: "function")
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                        Button {
                            UIPasteboard.general.string = cabalDependency
                            copiedDep = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                await MainActor.run { copiedDep = false }
                            }
                        } label: {
                            Label(copiedDep ? "已复制依赖" : "复制 Cabal 依赖", systemImage: copiedDep ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                        if let url = URL(string: package.hackageUrl) {
                            Button {
                                onOpenURL(url)
                            } label: {
                                Label("Hackage 主页", systemImage: "safari")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        }
                    }

                    HairlineDivider(structural: true)
                }

                if !package.synopsis.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        EditorialSectionHeader(
                            eyebrow: "SYNOPSIS",
                            title: "包简介"
                        )

                        Text(package.synopsis)
                            .font(EditorialFonts.leadProse)
                            .foregroundStyle(palette.ink.opacity(0.92))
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
                }

                CodePlateView(
                    title: "build-depends 配置片段",
                    code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                    languageLabel: "Cabal"
                )

                // Metadata Plate
                VStack(alignment: .leading, spacing: 10) {
                    EditorialSectionHeader(
                        eyebrow: "PACKAGE METADATA",
                        title: "包元信息"
                    )

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        metadataTile(label: "最新版本", value: "v\(package.version)")
                        metadataTile(label: "历史发布", value: "\(package.versionCount) 个版本")
                        metadataTile(label: "生态分类", value: package.category)
                        metadataTile(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
                    }
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 24)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }
}
