import Observation
import SwiftUI
import UIKit

// MARK: - Hackage Explorer Scope & Sub-Scopes

private enum HackageExplorerScope: String, CaseIterable, Identifiable {
    case curated = "精选 Base (27)"
    case fullIndex = "Hackage 全量索引"

    var id: String { rawValue }
}

private enum HackageFullSubScope: String, CaseIterable, Identifiable {
    case signatures = "函数与类型签名"
    case packages = "热门包目录"

    var id: String { rawValue }
}

// MARK: - Hackage Explorer View

public struct HackageExplorerView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.openURL) private var openURL

    @State private var scope: HackageExplorerScope = .curated
    @State private var fullSubScope: HackageFullSubScope = .signatures
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"
    @State private var expandedLawIds: Set<String> = []
    @State private var copiedItemId: String? = nil

    private static let renderLimit = 100

    public init() {}

    private var normalizedQuery: String {
        store.hackageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var curatedCategories: [String] {
        let order = ["function", "typeclass", "foldable", "monad"]
        let existing = Set(repository.hackageSignatures.map { $0.category })
        let ordered = order.filter { existing.contains($0) }
        let rest = existing.subtracting(ordered).sorted()
        return ordered + rest
    }

    private var filteredCuratedSignatures: [HackageSignature] {
        repository.hackageSignatures.filter { sig in
            if selectedCuratedCategory != "ALL" && sig.category != selectedCuratedCategory {
                return false
            }
            guard !normalizedQuery.isEmpty else { return true }
            let haystack = "\(sig.name) \(sig.module) \(sig.signature) \(sig.summary) \(sig.category)".lowercased()
            return haystack.contains(normalizedQuery)
        }
    }

    private var corePackageFilterOptions: [String] {
        let fromDataset = repository.hackageIndex.corePackages.map { $0.name }
        if !fromDataset.isEmpty {
            return Array(fromDataset.prefix(12))
        }
        return ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
    }

    private var topPackageCategories: [HackageIndexCategory] {
        Array((repository.hackageIndex.categories ?? []).prefix(12))
    }

    private var matchedIndexSignatures: [HackageIndexSignature] {
        let all = repository.hackageIndex.signatures
        guard !all.isEmpty else { return [] }

        return all.filter { sig in
            if selectedIndexPackage != "ALL" && sig.packageName != selectedIndexPackage {
                return false
            }
            if selectedIndexKind != "ALL" && sig.kind.lowercased() != selectedIndexKind {
                return false
            }
            guard !normalizedQuery.isEmpty else { return true }
            if sig.symbolName.lowercased().contains(normalizedQuery) { return true }
            if sig.typeSignature.lowercased().contains(normalizedQuery) { return true }
            if sig.moduleName.lowercased().contains(normalizedQuery) { return true }
            if sig.packageName.lowercased().contains(normalizedQuery) { return true }
            if let doc = sig.docSummary, doc.lowercased().contains(normalizedQuery) { return true }
            return false
        }
    }

    private var matchedIndexPackages: [HackageIndexPackage] {
        let all = repository.hackageIndex.packages
        guard !all.isEmpty else { return [] }

        return all.filter { pkg in
            if selectedPackageCategory != "ALL" && !pkg.category.localizedCaseInsensitiveContains(selectedPackageCategory) {
                return false
            }
            guard !normalizedQuery.isEmpty else { return true }
            if pkg.name.lowercased().contains(normalizedQuery) { return true }
            if pkg.synopsis.lowercased().contains(normalizedQuery) { return true }
            if pkg.category.lowercased().contains(normalizedQuery) { return true }
            return false
        }
    }

    public var body: some View {
        @Bindable var bindableStore = store

        VStack(spacing: 0) {
            headerControlPanel(queryBinding: $bindableStore.hackageSearchQuery)
            HairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch scope {
                    case .curated:
                        curatedListContent
                    case .fullIndex:
                        fullIndexContent
                    }
                }
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                .padding(.vertical, 20)
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .task {
            await repository.loadHackageIndexIfNeeded()
        }
    }

    // MARK: - Top Control Panel

    private func headerControlPanel(queryBinding: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("HACKAGE REFERENCE & HOOGLE-STYLE INDEX")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                    Text("Hackage 签名与定律速查")
                        .font(EditorialFonts.sectionHeading)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 8)

                if repository.isLoadingHackageIndex {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("索引后台载入中…")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.secondaryInk)
                    }
                } else if repository.isHackageIndexLoaded {
                    EditorialBadge(
                        "\(repository.hackageIndex.signatures.count) 签名 · \(repository.hackageIndex.packages.count) 包",
                        tone: .verified
                    )
                }
            }

            // Scope Switcher
            Picker("检索范围", selection: $scope) {
                Text("精选 Base 签名与定律 (\(repository.hackageSignatures.count))")
                    .tag(HackageExplorerScope.curated)
                Text(fullIndexScopeTitle)
                    .tag(HackageExplorerScope.fullIndex)
            }
            .pickerStyle(.segmented)

            // Search Input bound directly to store.hackageSearchQuery
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                TextField("搜索函数名、类型签名（如 (a -> b) -> [a] -> [b]）、模块或包名…", text: queryBinding)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.ink)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .accessibilityLabel("搜索 Hackage 签名或包")

                if !store.hackageSearchQuery.isEmpty {
                    Button {
                        store.hackageSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("清除搜索词")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.structuralRule, lineWidth: 1)
            )

            // Contextual Filter Chips
            if scope == .curated {
                curatedFilterStrip
            } else {
                fullIndexFilterStrip
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
        .padding(.vertical, 16)
        .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
        .background(palette.folio)
    }

    private var fullIndexScopeTitle: String {
        if repository.isHackageIndexLoaded {
            return "Hackage 全量索引 (\(repository.hackageIndex.signatures.count) / \(repository.hackageIndex.packages.count) 包)"
        }
        return "Hackage 全量索引 (13,266 签名 / 1,500 包)"
    }

    private var curatedFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "全部 (\(repository.hackageSignatures.count))", isSelected: selectedCuratedCategory == "ALL") {
                    selectedCuratedCategory = "ALL"
                }

                ForEach(curatedCategories, id: \.self) { category in
                    filterChip(title: curatedCategoryLabel(category), isSelected: selectedCuratedCategory == category) {
                        selectedCuratedCategory = category
                    }
                }
            }
        }
    }

    private var fullIndexFilterStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(HackageFullSubScope.allCases) { sub in
                    let isSelected = fullSubScope == sub
                    Button {
                        fullSubScope = sub
                    } label: {
                        Text(sub == .signatures ? "全量签名 (\(repository.hackageIndex.signatures.count))" : "热门包目录 (\(repository.hackageIndex.packages.count))")
                            .font(EditorialFonts.captionProse)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? palette.accentTint : palette.canvas)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : palette.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                }
            }

            if fullSubScope == .signatures {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部包", isSelected: selectedIndexPackage == "ALL") {
                            selectedIndexPackage = "ALL"
                        }
                        ForEach(corePackageFilterOptions, id: \.self) { pkgName in
                            filterChip(title: pkgName, isSelected: selectedIndexPackage == pkgName) {
                                selectedIndexPackage = pkgName
                            }
                        }

                        Divider()
                            .frame(height: 18)
                            .padding(.horizontal, 4)

                        ForEach(["ALL", "function", "typeclass", "data"], id: \.self) { kind in
                            filterChip(
                                title: kind == "ALL" ? "全种类" : kind,
                                isSelected: selectedIndexKind == kind
                            ) {
                                selectedIndexKind = kind
                            }
                        }
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部分类", isSelected: selectedPackageCategory == "ALL") {
                            selectedPackageCategory = "ALL"
                        }
                        ForEach(topPackageCategories) { cat in
                            filterChip(
                                title: "\(cat.category) (\(cat.count))",
                                isSelected: selectedPackageCategory == cat.category
                            ) {
                                selectedPackageCategory = cat.category
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Curated Base Signatures (27)

    private var curatedListContent: some View {
        let items = filteredCuratedSignatures

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("共匹配 \(items.count) 条精选 Base 签名")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.secondaryInk)

                Spacer()

                if !normalizedQuery.isEmpty {
                    Button("转到 13,266 全量索引检索 →") {
                        scope = .fullIndex
                        fullSubScope = .signatures
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }

            if items.isEmpty {
                emptySearchCard(
                    message: "精选 Base 签名中未找到「\(store.hackageSearchQuery)」。",
                    offerFullIndexJump: true
                )
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(items) { sig in
                        curatedSignatureCard(sig)
                    }
                }
            }
        }
    }

    private func curatedSignatureCard(_ sig: HackageSignature) -> some View {
        let laws = sig.laws ?? []
        let isLawsExpanded = expandedLawIds.contains(sig.id)
        let isCopied = copiedItemId == sig.id

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(sig.name)
                    .font(EditorialFonts.subheading)
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)

                EditorialBadge(sig.module, tone: .neutral)
                EditorialBadge(curatedCategoryLabel(sig.category), tone: .accent)

                Spacer(minLength: 6)

                Button {
                    copySignature(sig.signature, id: sig.id)
                } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(isCopied ? palette.verified : palette.secondaryInk)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制 \(sig.name) 签名")
            }

            // Signature Code Strip
            ScrollView(.horizontal, showsIndicators: false) {
                Text(sig.signature)
                    .font(EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(sig.summary)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)

            // Expandable Algebraic Laws
            if !laws.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        toggleLaws(for: sig.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "function")
                                .font(.caption)
                                .foregroundStyle(palette.accent)
                            Text("代数定律（\(laws.count) 条）")
                                .font(EditorialFonts.captionProse)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accent)
                            Spacer()
                            Image(systemName: isLawsExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("\(isLawsExpanded ? "收起" : "展开") \(sig.name) 的 \(laws.count) 条代数定律")

                    if isLawsExpanded {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(laws) { law in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(law.name)
                                        .font(EditorialFonts.captionProse)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.ink)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(law.equation)
                                            .font(EditorialFonts.codeInline)
                                            .foregroundStyle(palette.accent)
                                            .textSelection(.enabled)
                                    }

                                    Text(law.explanation)
                                        .font(EditorialFonts.footnote)
                                        .foregroundStyle(palette.secondaryInk)
                                        .lineSpacing(3)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
            }

            // Action Row
            HStack(spacing: 10) {
                Button {
                    queryInGhci(symbolName: sig.name, isTypeclass: sig.category == "typeclass" || sig.category == "monad")
                } label: {
                    Label("在 GHCi 测试", systemImage: "play.fill")
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("在 GHCi 中查询 \(sig.name)")

                if let url = URL(string: sig.hackageUrl) {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Hackage 文档", systemImage: "safari")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .draggable(sig.signature)
        .contextMenu {
            Button("复制签名", systemImage: "doc.on.doc") {
                copySignature(sig.signature, id: sig.id)
            }
            Button("在 GHCi 查询 :t", systemImage: "function") {
                store.openInGhci(code: sig.name, command: .type, autoRun: true)
            }
            Button("在 GHCi 查询 :info", systemImage: "info.circle") {
                store.openInGhci(code: sig.name, command: .info, autoRun: true)
            }
            if let url = URL(string: sig.hackageUrl) {
                Button("在 Safari 打开 Hackage", systemImage: "safari") {
                    openURL(url)
                }
            }
        }
    }

    // MARK: - Full Hackage Index (13,266 Signatures / 1,500 Packages)

    @ViewBuilder
    private var fullIndexContent: some View {
        if !repository.isHackageIndexLoaded {
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text("正在后台异步解码 Hackage 全量索引（13,266 签名 / 1,500 包）…")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        } else if fullSubScope == .signatures {
            fullIndexSignaturesList
        } else {
            fullIndexPackagesList
        }
    }

    private var fullIndexSignaturesList: some View {
        let allMatches = matchedIndexSignatures
        let displayed = Array(allMatches.prefix(Self.renderLimit))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(
                    allMatches.count > Self.renderLimit
                        ? "共匹配 \(allMatches.count) 条签名 · 展示前 \(Self.renderLimit) 条以保持 120fps 流畅滚动"
                        : "共匹配 \(allMatches.count) 条签名"
                )
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)

                Spacer()

                if selectedIndexPackage != "ALL" || selectedIndexKind != "ALL" {
                    Button("清除筛选") {
                        selectedIndexPackage = "ALL"
                        selectedIndexKind = "ALL"
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }

            if displayed.isEmpty {
                emptySearchCard(
                    message: "在 13,266 条 Hackage 索引中未匹配到结果，请尝试缩短搜索词或切换包筛选。",
                    offerFullIndexJump: false
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(displayed) { item in
                        indexSignatureRow(item)
                    }
                }
            }
        }
    }

    private func indexSignatureRow(_ item: HackageIndexSignature) -> some View {
        let fullSignature = item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
        let isCopied = copiedItemId == item.id

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(item.symbolName)
                    .font(EditorialFonts.codeBody)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)

                EditorialBadge(item.packageName, tone: .accent)
                EditorialBadge(item.moduleName, tone: .neutral)
                EditorialBadge(item.kind, tone: .neutral)

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Button {
                        copySignature(fullSignature, id: item.id)
                    } label: {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(isCopied ? palette.verified : palette.secondaryInk)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("复制 \(item.symbolName) 签名")

                    Button {
                        store.openInGhci(code: item.symbolName, command: item.kind == "typeclass" ? .info : .type, autoRun: true)
                    } label: {
                        Text(item.kind == "typeclass" ? ":info" : ":t")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("在 GHCi 中查询 \(item.symbolName)")
                }
            }

            if !item.typeSignature.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(fullSignature)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(doc)
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
        .draggable(fullSignature)
        .contextMenu {
            Button("复制签名", systemImage: "doc.on.doc") {
                copySignature(fullSignature, id: item.id)
            }
            Button("在 GHCi 查询 :t", systemImage: "function") {
                store.openInGhci(code: item.symbolName, command: .type, autoRun: true)
            }
            if let url = URL(string: item.hackageUrl) {
                Button("在 Safari 打开 Hackage", systemImage: "safari") {
                    openURL(url)
                }
            }
        }
    }

    private var fullIndexPackagesList: some View {
        let allMatches = matchedIndexPackages
        let displayed = Array(allMatches.prefix(Self.renderLimit))

        return VStack(alignment: .leading, spacing: 12) {
            Text(
                allMatches.count > Self.renderLimit
                    ? "共匹配 \(allMatches.count) 个 Hackage 包 · 展示前 \(Self.renderLimit) 个"
                    : "共匹配 \(allMatches.count) 个 Hackage 包"
            )
            .font(EditorialFonts.footnote)
            .foregroundStyle(palette.secondaryInk)

            if displayed.isEmpty {
                emptySearchCard(
                    message: "在 1,500 个热门包目录中未找到匹配项。",
                    offerFullIndexJump: false
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(displayed) { pkg in
                        indexPackageRow(pkg)
                    }
                }
            }
        }
    }

    private func indexPackageRow(_ pkg: HackageIndexPackage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(pkg.name)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)

                EditorialBadge("v\(pkg.version)", tone: .accent)
                EditorialBadge(pkg.category, tone: .neutral)

                Spacer(minLength: 4)

                if pkg.reverseDeps > 0 {
                    EditorialBadge("\(pkg.reverseDeps) 被依赖", tone: .verified)
                }
            }

            if !pkg.synopsis.isEmpty {
                Text(pkg.synopsis)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(3)
            }

            HStack(spacing: 10) {
                if !pkg.license.isEmpty {
                    Text("License: \(pkg.license)")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer()

                Button("查看包内签名") {
                    selectedIndexPackage = pkg.name
                    fullSubScope = .signatures
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))

                if let url = URL(string: pkg.hackageUrl) {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Hackage", systemImage: "safari")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
        .contextMenu {
            Button("复制包名", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = pkg.name
            }
            if let url = URL(string: pkg.hackageUrl) {
                Button("在 Safari 打开 Hackage", systemImage: "safari") {
                    openURL(url)
                }
            }
        }
    }

    // MARK: - Helpers

    private func emptySearchCard(message: String, offerFullIndexJump: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "books.vertical")
                .font(.title2)
                .foregroundStyle(palette.mutedInk)
            Text(message)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                if offerFullIndexJump {
                    Button("在全量索引中搜索") {
                        scope = .fullIndex
                        fullSubScope = .signatures
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }

                Button("清空搜索词") {
                    store.hackageSearchQuery = ""
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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

    private func curatedCategoryLabel(_ raw: String) -> String {
        switch raw.lowercased() {
        case "function": return "核心函数"
        case "typeclass": return "类型类"
        case "foldable": return "Foldable 折叠"
        case "monad": return "Monad 与效应"
        default: return raw
        }
    }

    private func toggleLaws(for id: String) {
        let update = {
            if expandedLawIds.contains(id) {
                expandedLawIds.remove(id)
            } else {
                expandedLawIds.insert(id)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeOut(duration: 0.18), update)
        }
    }

    private func queryInGhci(symbolName: String, isTypeclass: Bool) {
        let cleanSymbol = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        let command: GhciCommand = isTypeclass ? .info : .type
        store.openInGhci(code: cleanSymbol, command: command, autoRun: true)
    }

    private func copySignature(_ signature: String, id: String) {
        UIPasteboard.general.string = signature
        copiedItemId = id
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if copiedItemId == id {
                    copiedItemId = nil
                }
            }
        }
    }
}
