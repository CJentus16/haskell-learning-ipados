import SwiftUI

// MARK: - Studio Reference View: Curated Signature

struct CuratedSignatureDocView: View {
    let signature: HackageSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onExploreFullIndex: () -> Void
    private let highlightedLawsById: [String: AttributedString]

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        signature: HackageSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onExploreFullIndex: @escaping () -> Void
    ) {
        self.signature = signature
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onExploreFullIndex = onExploreFullIndex
        if let laws = signature.laws, !laws.isEmpty {
            var map: [String: AttributedString] = [:]
            map.reserveCapacity(laws.count)
            let cache = HackageDeclarationHighlightCache.shared
            for law in laws {
                map[law.id] = cache.highlight(law.equation)
            }
            self.highlightedLawsById = map
        } else {
            self.highlightedLawsById = [:]
        }
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: signature.module, symbol: signature.name)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var metadataLine: String {
        var parts: [String] = [
            HackageLabels.curatedCategory(signature.category),
            signature.module
        ]
        if !isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
            parts.append(HackageLabels.conciseComplexity(complexity))
        }
        return parts.joined(separator: "  ·  ")
    }

    private var heroTitleSize: CGFloat {
        let count = signature.name.count
        if count <= 14 {
            return isRegularWidth ? 42 : 30
        } else if count <= 26 {
            return isRegularWidth ? 32 : 24
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            headerSection
            summarySection

            if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                exampleSection(example)
            }

            if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pitfallSection(pitfall)
            }

            if let laws = signature.laws, !laws.isEmpty {
                algebraicLawsSection(laws)
            }

            HackageReverseLinksSection(
                chapters: relatedChapters,
                typeclasses: relatedTypeclasses,
                onOpenChapter: onOpenChapter,
                onOpenTypeclass: onOpenTypeclass
            )

            exploreFullIndexFooter
        }
        .padding(.horizontal, isRegularWidth ? 40 : 20)
        .padding(.vertical, 32)
        .frame(maxWidth: 840, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Curated Signature Sections

    private var headerSection: some View {
        // Sculpted Architectural Header & Hero Signature Plate
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: 14, height: 3)
                            .accessibilityHidden(true)

                        Text(metadataLine)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Text(signature.name)
                        .font(EditorialFonts.scaledCode(heroTitleSize, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                HStack(alignment: .center, spacing: 10) {
                    if isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
                        complexityBadge(complexity)
                    }

                    StudioBookmarkButton(
                        isBookmarked: isBookmarked,
                        style: .circle,
                        accessibilityItemName: signature.name,
                        action: onToggleBookmark
                    )
                }
            }

            HeroDeclarationPlate(
                declaration: signature.signature,
                importLine: importStatement
            )
        }
    }

    private func complexityBadge(_ complexity: String) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text("复杂度")
                .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
            Text(HackageLabels.conciseComplexity(complexity))
                .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var summarySection: some View {
        // Semantic intuition lead prose directly beneath hero declaration
        EditorialInlineText(
            signature.summary,
            font: EditorialFonts.leadProse,
            color: palette.ink,
            codePointSize: 16,
            lineSpacing: 8
        )
        .textSelection(.enabled)
    }

    private func exampleSection(_ example: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(title: "范式示例")

            CodePlateView(code: example)
        }
    }

    private func pitfallSection(_ pitfall: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(title: "工程避坑")

            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(palette.vermilion)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)

                EditorialInlineText(
                    pitfall,
                    font: EditorialFonts.scaledBody(fontScale),
                    color: palette.ink.opacity(palette.isDark ? 0.90 : 0.88),
                    codePointSize: 14.5,
                    lineSpacing: 6
                )
                .textSelection(.enabled)
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(palette.antiPatternSurface)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .accessibilityElement(children: .combine)
        }
    }

    private func algebraicLawsSection(_ laws: [TypeclassLaw]) -> some View {
        // 代数定律 (Clean hairline-ruled Swiss specification table)
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(title: "代数定律")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(laws.enumerated()), id: \.element.id) { index, law in
                    algebraicLawRow(index: index, law: law)

                    if index < laws.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 18)
                    }
                }
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.75
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func algebraicLawRow(index: Int, law: TypeclassLaw) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(String(format: "%02d", index + 1))
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.secondaryInk)
                .frame(minWidth: max(26, fontScale.scaledCodePoints(26)), minHeight: 24)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 0.9 : 0.5)
                )
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 10) {
                EditorialInlineText(
                    law.name,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                ScrollView(.horizontal) {
                    Text(highlightedLawsById[law.id] ?? AttributedString(law.equation))
                        .font(EditorialFonts.scaledCodeInline(fontScale))
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )

                EditorialInlineText(
                    law.explanation,
                    font: EditorialFonts.captionProse,
                    color: palette.secondaryInk,
                    codePointSize: 13.5,
                    lineSpacing: 5.5
                )
                .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var exploreFullIndexFooter: some View {
        // Quiet Cross-Navigation Footer
        HairlineDivider(structural: true)

        HStack {
            Spacer(minLength: 0)

            Button {
                onExploreFullIndex()
            } label: {
                Label("全量索引检索 \(signature.name)", systemImage: "magnifyingglass")
            }
            .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
        }
    }
}

// MARK: - Studio Reference View: Full Index Signature

struct IndexSignatureDocView: View {
    let item: HackageIndexSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        item: HackageIndexSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onFilterPackage: @escaping (String) -> Void
    ) {
        self.item = item
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onFilterPackage = onFilterPackage
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
    }

    private var heroSymbolSize: CGFloat {
        let count = item.symbolName.count
        if count <= 16 {
            return isRegularWidth ? 38 : 28
        } else if count <= 28 {
            return isRegularWidth ? 30 : 23
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Capsule()
                                .fill(palette.accent)
                                .frame(width: 14, height: 3)
                                .accessibilityHidden(true)

                            Text("\(item.packageName)  ·  \(item.moduleName)  ·  \(HackageLabels.indexKindChinese(item.kind))")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                        }

                        Text(item.symbolName)
                            .font(EditorialFonts.scaledCode(heroSymbolSize, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 12)

                    StudioBookmarkButton(
                        isBookmarked: isBookmarked,
                        style: .circle,
                        accessibilityItemName: item.symbolName,
                        action: onToggleBookmark
                    )
                }

                HeroDeclarationPlate(
                    declaration: fullSignature,
                    importLine: importStatement
                )
            }

            if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                EditorialInlineText(
                    doc,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 15.5,
                    lineSpacing: 8
                )
                .textSelection(.enabled)
            }

            HackageReverseLinksSection(
                chapters: relatedChapters,
                typeclasses: relatedTypeclasses,
                onOpenChapter: onOpenChapter,
                onOpenTypeclass: onOpenTypeclass
            )

            HairlineDivider(structural: true)

            HStack {
                Spacer(minLength: 0)

                Button {
                    onFilterPackage(item.packageName)
                } label: {
                    Label("查看 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
            }
        }
        .padding(.horizontal, isRegularWidth ? 40 : 20)
        .padding(.vertical, 32)
        .frame(maxWidth: 840, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Studio Reference View: Ecosystem Package

struct IndexPackageDocView: View {
    let package: HackageIndexPackage
    let isBookmarked: Bool
    let hasIndexedSignatures: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        package: HackageIndexPackage,
        isBookmarked: Bool,
        hasIndexedSignatures: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onBrowsePackageSignatures: @escaping (String) -> Void
    ) {
        self.package = package
        self.isBookmarked = isBookmarked
        self.hasIndexedSignatures = hasIndexedSignatures
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onBrowsePackageSignatures = onBrowsePackageSignatures
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    private var metadataLine: String {
        "\(package.category)  ·  v\(package.version)"
    }

    private var heroPackageSize: CGFloat {
        if package.name.count <= 16 {
            return isRegularWidth ? 40 : 28
        }
        return isRegularWidth ? 30 : 23
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            headerSection

            if !package.synopsis.isEmpty {
                EditorialInlineText(
                    package.synopsis,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .textSelection(.enabled)
            }

            CodePlateView(
                code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                languageLabel: "Cabal"
            )

            packageSpecsSection

            HackageReverseLinksSection(
                chapters: relatedChapters,
                typeclasses: relatedTypeclasses,
                onOpenChapter: onOpenChapter,
                onOpenTypeclass: onOpenTypeclass
            )
        }
        .padding(.horizontal, isRegularWidth ? 40 : 20)
        .padding(.vertical, 32)
        .frame(maxWidth: 840, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Package Doc Sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 14, height: 3)
                    .accessibilityHidden(true)

                Text(metadataLine)
                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            if isRegularWidth {
                regularHeaderRow
            } else {
                compactHeaderStack
            }

            HairlineDivider(structural: true)
                .padding(.top, 4)
        }
    }

    private var regularHeaderRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(package.name)
                .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 12)

            StudioBookmarkButton(
                isBookmarked: isBookmarked,
                style: .circle,
                accessibilityItemName: package.name,
                action: onToggleBookmark
            )

            if hasIndexedSignatures {
                browseSignaturesButton
                    .fixedSize()
            }
        }
    }

    private var compactHeaderStack: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Text(package.name)
                    .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                StudioBookmarkButton(
                    isBookmarked: isBookmarked,
                    style: .circle,
                    accessibilityItemName: package.name,
                    action: onToggleBookmark
                )
            }

            if hasIndexedSignatures {
                browseSignaturesButton
            }
        }
    }

    private var browseSignaturesButton: some View {
        Button {
            onBrowsePackageSignatures(package.name)
        } label: {
            Label("浏览包内签名", systemImage: "function")
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
    }

    private var packageSpecsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(title: "包规格")

            VStack(spacing: 0) {
                specRow(label: "最新版本", value: "v\(package.version)")
                HairlineDivider()
                    .padding(.horizontal, 18)
                specRow(label: "历史发布", value: "\(package.versionCount) 个版本")
                if package.reverseDeps > 0 {
                    HairlineDivider()
                        .padding(.horizontal, 18)
                    specRow(label: "反向依赖", value: "\(package.reverseDeps) 个包")
                }
                HairlineDivider()
                    .padding(.horizontal, 18)
                specRow(label: "生态分类", value: package.category)
                HairlineDivider()
                    .padding(.horizontal, 18)
                specRow(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.75
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func specRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: fontScale == .large ? 104 : 88, alignment: .leading)

            Text(value)
                .font(EditorialFonts.scaledCode(14, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink)
                .textSelection(.enabled)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }
}
