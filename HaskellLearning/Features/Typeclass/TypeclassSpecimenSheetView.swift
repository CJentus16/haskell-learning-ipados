import SwiftUI

// MARK: - Native Spatial Detent Monograph Sheet (`TypeclassSpecimenSheetView`)

struct TypeclassSpecimenSheetView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    let node: TypeclassNode?
    let dataset: TypeclassGraphDataset
    let repository: CurriculumRepository
    let orderedAncestors: [String]
    let activeDescendantsCount: Int
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    @State private var relatedHoles: [TypedHoleChallenge] = []
    @State private var relatedPatterns: [FPPatternItem] = []

    var body: some View {
        Group {
            if let node {
                specimenScrollContent(for: node)
            } else {
                ContentUnavailableView(
                    "轻点任一类型类节点",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("查看超类约束链、最小完整定义、代数定律与经典实例。")
                )
            }
        }
        .background(palette.folio.ignoresSafeArea())
        .task(id: node?.id) {
            if let node {
                relatedHoles = repository.typedHoles(relatedToTypeclass: node.id)
                relatedPatterns = matchingPatterns(for: node)
            } else {
                relatedHoles = []
                relatedPatterns = []
            }
        }
    }

    // MARK: - Monograph Scroll Body & Sections

    private func specimenScrollContent(for node: TypeclassNode) -> some View {
        let hasExtendedDescendants = activeDescendantsCount > node.subclasses.count
        let baseLabelWidth: CGFloat = hasExtendedDescendants ? 58 : 36
        let lineageLabelWidth: CGFloat = ceil(baseLabelWidth * fontScale.scaleMultiplier)

        return ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Color.clear
                        .frame(height: 0)
                        .id("specimen-top")

                    monographHeaderSection(for: node)

                    HairlineDivider()

                    primaryDefinitionSection(for: node)

                    if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                        lineageMatrixSection(
                            for: node,
                            hasExtendedDescendants: hasExtendedDescendants,
                            labelWidth: lineageLabelWidth
                        )
                    }

                    if !node.minimalDefinition.isEmpty {
                        monographCodePlate(
                            title: "最小完整定义",
                            code: node.minimalDefinition,
                            accentColor: palette.accent
                        )
                    }

                    if !node.laws.isEmpty {
                        HairlineDivider()
                        algebraicLawsSection(laws: node.laws)
                    }

                    if !node.instances.isEmpty {
                        HairlineDivider()
                        containerInstancesSection(instances: node.instances)
                    }

                    HairlineDivider()

                    deepLinksSection(for: node)
                }
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .onChange(of: node.id) { _, _ in
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    scrollProxy.scrollTo("specimen-top", anchor: .top)
                }
            }
        }
    }

    private func monographHeaderSection(for node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 10) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 22, height: 3)
                    .accessibilityHidden(true)

                HStack(spacing: 6) {
                    if let cluster = repository.typeclassCluster(id: node.cluster) {
                        Text(cluster.labelZh)
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(node.module)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 32, height: 32)
                        .background(palette.linen, in: Circle())
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                .hoverEffect(.highlight)
                .accessibilityLabel("关闭类型类详情")
            }

            Text(node.id)
                .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(node.kind)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                node.intuition,
                font: EditorialFonts.scaledBody(fontScale),
                color: palette.secondaryInk,
                codePointSize: 14,
                lineSpacing: 5.5 * fontScale.scaleMultiplier
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func primaryDefinitionSection(for node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let primaryMethod = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) {
                GeckoTypeSignatureDiagram(
                    title: "类型结构图谱",
                    methodName: primaryMethod.methodName,
                    signature: primaryMethod.typeSignature,
                    holeState: .none,
                    candidateComparison: nil,
                    contextBlueprint: nil,
                    surfaceStyle: .sheet
                )
            }

            if !node.coreSignature.isEmpty {
                monographCodePlate(
                    title: "核心类定义",
                    code: node.coreSignature,
                    accentColor: palette.structuralRule
                )
            }
        }
    }

    private func lineageMatrixSection(
        for node: TypeclassNode,
        hasExtendedDescendants: Bool,
        labelWidth: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("关系谱系")
                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)

            VStack(alignment: .leading, spacing: 8) {
                if !orderedAncestors.isEmpty {
                    lineageChipRow(
                        title: "超类",
                        ids: orderedAncestors,
                        tone: .accent,
                        labelWidth: labelWidth
                    )
                }
                if !node.subclasses.isEmpty {
                    lineageChipRow(
                        title: hasExtendedDescendants ? "直属子类" : "子类",
                        ids: node.subclasses,
                        tone: .verified,
                        labelWidth: labelWidth
                    )
                }
                if let companions = node.companions, !companions.isEmpty {
                    lineageChipRow(
                        title: "关联",
                        ids: companions,
                        tone: .neutral,
                        labelWidth: labelWidth
                    )
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private func algebraicLawsSection(laws: [TypeclassLaw]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sheetSectionHeader("代数定律", count: laws.count)

            ForEach(Array(laws.enumerated()), id: \.element.id) { idx, law in
                algebraicLawRow(law, index: idx)

                if idx < laws.count - 1 {
                    HairlineDivider()
                }
            }
        }
    }

    private func algebraicLawRow(_ law: TypeclassLaw, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(format: "%02d", index + 1))
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)

                Text(law.name)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            HStack(spacing: 0) {
                Rectangle()
                    .fill(palette.accent.opacity(palette.isDark ? 0.55 : 0.45))
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(HaskellSyntaxHighlighter.highlight(law.equation))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)

            EditorialInlineText(
                law.explanation,
                font: EditorialFonts.scaledCaption(fontScale),
                color: palette.secondaryInk,
                codePointSize: 13,
                lineSpacing: 5 * fontScale.scaleMultiplier
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func containerInstancesSection(instances: [TypeclassInstanceExample]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sheetSectionHeader("常见容器实例", count: instances.count)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(instances.enumerated()), id: \.element.id) { idx, inst in
                    containerInstanceRow(inst)

                    if idx < instances.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 14)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func containerInstanceRow(_ inst: TypeclassInstanceExample) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(inst.container)
                    .font(
                        EditorialFonts.scaledCode(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.tintedSelectionInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        palette.tintedSelectionFill,
                        in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(
                                palette.tintedSelectionBorder,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )

                Spacer(minLength: 4)
            }

            if !inst.note.isEmpty {
                EditorialInlineText(
                    inst.note,
                    font: EditorialFonts.scaledCaption(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 12.5,
                    lineSpacing: 4.2 * fontScale.scaleMultiplier
                )
                .fixedSize(horizontal: false, vertical: true)
            }

            if !inst.snippet.isEmpty {
                Text(HaskellSyntaxHighlighter.highlight(inst.snippet))
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .lineSpacing(4.0 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        palette.codeWell,
                        in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func deepLinksSection(for node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sheetSectionHeader("深入探索", count: nil)

            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                StudioCrossLinkPill(
                    destination: .chapter,
                    title: "第 \(node.chapterId) 章",
                    prominence: .primary,
                    reduceMotion: reduceMotion
                ) {
                    onOpenChapter(node.chapterId)
                }
                .accessibilityLabel("跳转至\(node.chapterLabel)")

                StudioCrossLinkPill(
                    destination: .hackage,
                    title: "Hackage",
                    prominence: .secondary,
                    reduceMotion: reduceMotion,
                    tint: palette.accent
                ) {
                    onOpenHackage(node.id)
                }
                .accessibilityLabel("在 Hackage 中检索 \(node.id)")

                if let firstHole = relatedHoles.first {
                    StudioCrossLinkPill(
                        destination: .typeclass,
                        title: firstHole.title,
                        prominence: .secondary,
                        reduceMotion: reduceMotion
                    ) {
                        onOpenTypedHole(firstHole.id)
                    }
                    .accessibilityLabel("前往 Typed Hole 推导题：\(firstHole.title)")
                }

                ForEach(relatedPatterns) { pattern in
                    StudioCrossLinkPill(
                        destination: .pattern,
                        title: pattern.title,
                        prominence: .secondary,
                        reduceMotion: reduceMotion
                    ) {
                        onOpenPattern(pattern.id)
                    }
                }
            }
        }
    }

    // MARK: - Shared Monograph Primitives

    private func sheetSectionHeader(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 4)
        }
    }

    private func monographCodePlate(
        title: String,
        code: String,
        accentColor: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.68))

                HairlineDivider()

                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
    }

    private func lineageChipRow(
        title: String,
        ids: [String],
        tone: EditorialBadgeTone,
        labelWidth: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.top, 6)

            TypeclassChipFlowLayout(horizontalSpacing: 7, verticalSpacing: 6) {
                ForEach(ids, id: \.self) { targetId in
                    Button {
                        onSelectRelatedNode(targetId)
                    } label: {
                        lineageChipPill(targetId, tone: tone)
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func lineageChipPill(_ text: String, tone: EditorialBadgeTone) -> some View {
        let fg: Color = {
            switch tone {
            case .accent: return palette.accent
            case .verified: return palette.verified
            case .warn: return palette.warn
            case .fault: return palette.fault
            case .neutral: return palette.secondaryInk
            }
        }()
        let bg: Color = {
            switch tone {
            case .accent: return palette.accentTint
            case .verified: return palette.verifiedTint
            case .warn: return palette.warnTint
            case .fault: return palette.faultTint
            case .neutral: return palette.linen
            }
        }()

        return Text(text)
            .font(
                EditorialFonts.scaledCode(
                    12.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                )
            )
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 32)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.22),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.6
                    )
            )
            .contentShape(Capsule())
    }

    private func matchingPatterns(for node: TypeclassNode) -> [FPPatternItem] {
        let key = node.id.lowercased()
        let matches = repository.fpPatterns.filter { pattern in
            pattern.relatedChapterIds.contains(node.chapterId)
                || pattern.title.lowercased().contains(key)
                || pattern.summary.lowercased().contains(key)
                || pattern.enTitle.lowercased().contains(key)
        }
        return Array(matches.prefix(4))
    }
}

// MARK: - Lightweight Wrapping Flow Layout for Sheet Lineage & Pattern Chips

struct TypeclassChipFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = rowHeight > 0 ? (currentY + rowHeight) : 0
        let finalWidth = proposal.width ?? measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + currentX, y: bounds.minY + currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
