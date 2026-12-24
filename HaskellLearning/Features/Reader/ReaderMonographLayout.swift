import SwiftUI
import UIKit

// MARK: - Single Source of Truth: Typography & Attributed-String Bridge for Pure UIKit Cells

enum ReaderUIKitTypography {
    static func font(
        baseSize: CGFloat,
        weight: UIFont.Weight = .regular,
        design: UIFontDescriptor.SystemDesign = .default,
        scale: ReaderFontScale
    ) -> UIFont {
        let pt = scale.scaledPoints(baseSize)
        let base = UIFont.systemFont(ofSize: pt, weight: weight)
        if design == .default { return base }
        if let desc = base.fontDescriptor.withDesign(design) {
            return UIFont(descriptor: desc, size: pt)
        }
        return base
    }

    static func codeFont(
        baseSize: CGFloat,
        weight: UIFont.Weight = .regular,
        scale: ReaderFontScale
    ) -> UIFont {
        UIFont.monospacedSystemFont(ofSize: scale.scaledCodePoints(baseSize), weight: weight)
    }

    static func headingFont(scale: ReaderFontScale) -> UIFont {
        font(baseSize: 22, weight: .semibold, design: .serif, scale: scale)
    }

    static func subheadFont(scale: ReaderFontScale) -> UIFont {
        font(baseSize: 18.5, weight: .semibold, design: .default, scale: scale)
    }

    static func cardTitleFont(scale: ReaderFontScale) -> UIFont {
        font(baseSize: 16.5, weight: .semibold, design: .default, scale: scale)
    }

    static func captionFont(scale: ReaderFontScale) -> UIFont {
        font(baseSize: 14.5, weight: .regular, design: .default, scale: scale)
    }

    static func footnoteFont(scale: ReaderFontScale) -> UIFont {
        font(baseSize: 13, weight: .regular, design: .default, scale: scale)
    }

    /// Converts a SwiftUI `AttributedString` (inline markdown or Haskell syntax-highlighted)
    /// into a crisp UIKit `NSAttributedString` preserving inline code runs, bold runs, and syntax colors.
    static func nsAttributedString(
        from source: AttributedString,
        baseFont: UIFont,
        baseColor: UIColor,
        inlineCodeFont: UIFont? = nil,
        inlineCodeColor: UIColor? = nil,
        lineSpacing: CGFloat = 0,
        preserveSyntaxColors: Bool = false
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakMode = .byWordWrapping

        let plainString = String(source.characters)
        guard !plainString.isEmpty else {
            return NSAttributedString(string: "", attributes: [.font: baseFont, .foregroundColor: baseColor])
        }

        let runs = source.runs
        // Fast path: single plain run without presentation intents or custom foreground color
        if runs.count <= 1, let only = runs.first,
           only.inlinePresentationIntent == nil,
           (!preserveSyntaxColors || only.foregroundColor == nil) {
            return NSAttributedString(
                string: plainString,
                attributes: [
                    .font: baseFont,
                    .foregroundColor: baseColor,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let boldFont: UIFont = {
            if let desc = baseFont.fontDescriptor.withSymbolicTraits(
                baseFont.fontDescriptor.symbolicTraits.union(.traitBold)
            ) {
                return UIFont(descriptor: desc, size: baseFont.pointSize)
            }
            return UIFont.systemFont(ofSize: baseFont.pointSize, weight: .bold)
        }()
        let resolvedCodeFont = inlineCodeFont ?? UIFont.monospacedSystemFont(
            ofSize: max(11.5, baseFont.pointSize - 1.5),
            weight: .medium
        )
        let resolvedCodeBoldFont = UIFont.monospacedSystemFont(
            ofSize: resolvedCodeFont.pointSize,
            weight: .semibold
        )
        let resolvedCodeColor = inlineCodeColor ?? baseColor

        let result = NSMutableAttributedString()
        for run in runs {
            let segment = String(source[run.range].characters)
            guard !segment.isEmpty else { continue }
            let intent = run.inlinePresentationIntent ?? []
            let isCode = intent.contains(.code)
            let isBold = intent.contains(.stronglyEmphasized)

            let runFont: UIFont
            let runColor: UIColor
            if isCode {
                runFont = isBold ? resolvedCodeBoldFont : resolvedCodeFont
                runColor = resolvedCodeColor
            } else {
                runFont = isBold ? boldFont : baseFont
                if preserveSyntaxColors, let fg = run.foregroundColor {
                    runColor = UIColor(fg)
                } else {
                    runColor = baseColor
                }
            }

            result.append(
                NSAttributedString(
                    string: segment,
                    attributes: [
                        .font: runFont,
                        .foregroundColor: runColor,
                        .paragraphStyle: paragraph
                    ]
                )
            )
        }
        return result
    }

    static func measureTextHeight(
        _ attributed: NSAttributedString,
        maxWidth: CGFloat
    ) -> CGFloat {
        guard attributed.length > 0 else { return 0 }
        let rect = attributed.boundingRect(
            with: CGSize(width: max(20, maxWidth), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(rect.height)
    }

    static func measureSingleLineWidth(_ text: String, font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    static func measurePlainHeight(
        _ text: String,
        font: UIFont,
        maxWidth: CGFloat,
        lineSpacing: CGFloat = 0
    ) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakMode = .byWordWrapping
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: max(20, maxWidth), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font, .paragraphStyle: paragraph],
            context: nil
        )
        return ceil(rect.height)
    }
}

// MARK: - Single Source of Truth: ReaderBlockMetrics

/// Viewport & typography geometry shared identically by:
/// 1. `ReaderProseRasterCache.premeasureActiveChapter` & `prewarmActiveChapter`
/// 2. `ReaderMonographLayout.prepare()`
/// 3. Every pure-UIKit cell's `layoutSubviews()`
/// Guarantees 100% width-bucket cache hits (`0` synchronous CoreText misses mid-scroll!).
struct ReaderLayoutEnvironment: Equatable, Sendable {
    let viewportWidth: CGFloat
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let fontScale: ReaderFontScale
    let isHighContrast: Bool

    var proseHorizontalPadding: CGFloat { isRegularWidth ? 44 : 20 }
    var breakoutHorizontalPadding: CGFloat { isRegularWidth ? 32 : 16 }
    var topContentPadding: CGFloat { isRegularWidth ? 32 : 18 }
    var bottomContentPadding: CGFloat { 104 }

    var proseColumnWidth: CGFloat {
        min(proseMaxWidth, max(200, viewportWidth - 2 * proseHorizontalPadding))
    }

    var breakoutColumnWidth: CGFloat {
        min(breakoutMaxWidth, max(200, viewportWidth - 2 * breakoutHorizontalPadding))
    }

    func columnWidth(isBreakout: Bool) -> CGFloat {
        isBreakout ? breakoutColumnWidth : proseColumnWidth
    }

    func columnOriginX(isBreakout: Bool) -> CGFloat {
        let colW = columnWidth(isBreakout: isBreakout)
        return floor(max(0, (viewportWidth - colW) * 0.5))
    }
}

/// Exact precomputed geometry for a CodePlate (standalone or embedded in GHC Extension / Deep Insight).
struct ReaderCodePlateMetrics: Sendable {
    let totalHeight: CGFloat
    let hasHeader: Bool
    let headerHeight: CGFloat
    let codeSurfaceHeight: CGFloat
    let hasFooter: Bool
    let footerHeight: CGFloat
    let outputRowHeight: CGFloat
    let descriptionWidth: CGFloat
    let descriptionWidthBucket: Int
    let descriptionHeight: CGFloat
    let outputBadgeWidth: CGFloat
}

/// Exact precomputed geometry for a KeyPoints card (with constant row geometry so toggling highlight never shifts layout!).
struct ReaderKeyPointsMetrics: Sendable {
    let totalHeight: CGFloat
    let headerHeight: CGFloat
    let proseWidth: CGFloat
    let proseWidthBucket: Int
    let rowHeights: [CGFloat]
    let proseHeights: [CGFloat]
}

enum ReaderBlockMetrics {
    // Shared structural layout constants (used by BOTH layout measurement & cell `layoutSubviews`)
    static let keyPointsRailLeading: CGFloat = 6
    static let keyPointsRailWidth: CGFloat = 2.5
    static let keyPointsContentLeading: CGFloat = 12
    static let keyPointsContentTrailing: CGFloat = 18
    static let keyPointsContentVertical: CGFloat = 16
    static let keyPointsHeaderSpacing: CGFloat = 12
    static let keyPointsRowSpacing: CGFloat = 8
    static let keyPointsRowHorizontalPad: CGFloat = 8
    static let keyPointsRowVerticalPad: CGFloat = 6
    static let keyPointsRowRailSlot: CGFloat = 10.5 // 2.5pt rail + 8pt gap
    static let keyPointsIndexWidth: CGFloat = 22
    static let keyPointsIndexGap: CGFloat = 11
    static let keyPointsButtonGap: CGFloat = 8
    static let keyPointsButtonWidth: CGFloat = 44

    static let pitfallRailLeading: CGFloat = 6
    static let pitfallRailWidth: CGFloat = 3
    static let pitfallContentLeading: CGFloat = 14
    static let pitfallContentTrailing: CGFloat = 20
    static let pitfallContentVertical: CGFloat = 18

    static let derivationIndexWidth: CGFloat = 26
    static let derivationColumnGap: CGFloat = 14
    static let derivationNoteLeading: CGFloat = 2

    static let contrastInsightLeading: CGFloat = 14

    static let pitfallSummaryIndexWidth: CGFloat = 24
    static let pitfallSummaryGap: CGFloat = 14

    static let bridgeRailLeading: CGFloat = 6
    static let bridgeRailWidth: CGFloat = 2.5
    static let bridgeContentLeading: CGFloat = 14
    static let bridgeContentTrailing: CGFloat = 20

    // MARK: - Classification (Pure UIKit vs Hosted SwiftUI)

    static func isPureUIKit(_ kind: PreparedReaderBlockKind) -> Bool {
        switch kind {
        case .topAnchor,
             .leadParagraph,
             .bodyParagraph,
             .sectionHeading,
             .codePlate,
             .imperativeContrast,
             .derivationHeader,
             .derivationStep,
             .pitfall,
             .keyPoints,
             .monographDivision,
             .minorSubheading,
             .ghcExtension,
             .deepInsight,
             .pitfallSummaryItem,
             .reductionHandoff,
             .playgroundBridge:
            return true
        case .opener,
             .conceptMedia,
             .crossLinks,
             .takeaways,
             .quizzesHeader,
             .quiz,
             .exercise,
             .notes,
             .footer:
            return false
        }
    }

    // MARK: - Exact Inner Prose Widths

    static func keyPointsProseWidth(columnWidth: CGFloat) -> CGFloat {
        let contentW = columnWidth - (keyPointsRailLeading + keyPointsRailWidth + keyPointsContentLeading + keyPointsContentTrailing)
        let reserved = (keyPointsRowHorizontalPad * 2)
            + keyPointsRowRailSlot
            + keyPointsIndexWidth
            + keyPointsIndexGap
            + keyPointsButtonGap
            + keyPointsButtonWidth
        return max(120, contentW - reserved)
    }

    static func pitfallProseWidth(columnWidth: CGFloat) -> CGFloat {
        max(120, columnWidth - (pitfallRailLeading + pitfallRailWidth + pitfallContentLeading + pitfallContentTrailing))
    }

    static func derivationNoteProseWidth(columnWidth: CGFloat) -> CGFloat {
        max(120, columnWidth - (derivationIndexWidth + derivationColumnGap + derivationNoteLeading))
    }

    static func contrastInsightProseWidth(columnWidth: CGFloat) -> CGFloat {
        max(120, columnWidth - contrastInsightLeading)
    }

    static func codePlateDescriptionProseWidth(columnWidth: CGFloat) -> CGFloat {
        max(120, columnWidth - 32)
    }

    static func pitfallSummaryProseWidth(columnWidth: CGFloat) -> CGFloat {
        max(120, columnWidth - (pitfallSummaryIndexWidth + pitfallSummaryGap))
    }

    // MARK: - Exact Surface Collection for Premeasure, Prewarm & Prefetch

    static func collectProseItems(
        for block: PreparedReaderBlock,
        env: ReaderLayoutEnvironment
    ) -> [ReaderProseRasterCache.SurfaceWidthItem] {
        let colW = env.columnWidth(isBreakout: block.isBreakout)
        func item(_ s: PreparedProseSurface, width: CGFloat) -> ReaderProseRasterCache.SurfaceWidthItem {
            ReaderProseRasterCache.SurfaceWidthItem(
                surface: s,
                widthBucket: ReaderProseRasterCache.quantizedWidthBucket(for: width)
            )
        }

        switch block.kind {
        case .leadParagraph(let s), .bodyParagraph(let s):
            return [item(s, width: colW)]
        case .sectionHeading(let h):
            return [item(h.headingSurface, width: colW)]
        case .codePlate(let plate):
            if let desc = plate.descriptionSurface {
                return [item(desc, width: codePlateDescriptionProseWidth(columnWidth: colW))]
            }
            return []
        case .imperativeContrast(let c):
            return [item(c.insightSurface, width: contrastInsightProseWidth(columnWidth: colW))]
        case .derivationStep(let step):
            return [item(step.noteSurface, width: derivationNoteProseWidth(columnWidth: colW))]
        case .pitfall(let p):
            return [item(p.bodySurface, width: pitfallProseWidth(columnWidth: colW))]
        case .keyPoints(let kp):
            let w = keyPointsProseWidth(columnWidth: colW)
            return kp.items.map { item($0.surface, width: w) }
        case .ghcExtension(let ext):
            var items = [item(ext.summarySurface, width: colW)]
            if let desc = ext.example.descriptionSurface {
                items.append(item(desc, width: codePlateDescriptionProseWidth(columnWidth: colW)))
            }
            return items
        case .deepInsight(let ins):
            var items = [item(ins.bodySurface, width: colW)]
            if let desc = ins.code?.descriptionSurface {
                items.append(item(desc, width: codePlateDescriptionProseWidth(columnWidth: colW)))
            }
            return items
        case .pitfallSummaryItem(let ps):
            return [item(ps.detailSurface, width: pitfallSummaryProseWidth(columnWidth: colW))]
        case .opener(let o):
            if let s = env.isWideDetail ? o.epigraphQuoteWideSurface : o.epigraphQuoteNarrowSurface {
                return [item(s, width: max(120, colW - s.widthInset))]
            }
            return []
        case .takeaways(let t):
            return t.items.map { item($0.surface, width: max(120, colW - $0.surface.widthInset)) }
        case .quiz(let q):
            var items = [item(q.questionSurface, width: max(120, colW - q.questionSurface.widthInset))]
            for opt in q.options {
                items.append(item(opt.surface, width: max(120, colW - opt.surface.widthInset)))
            }
            return items
        case .exercise(let ex):
            var items = [item(ex.promptSurface, width: max(120, colW - ex.promptSurface.widthInset))]
            if let desc = ex.solutionPlate.descriptionSurface {
                items.append(item(desc, width: max(120, colW - desc.widthInset)))
            }
            return items
        case .footer(let f):
            if let ps = f.preview?.previewSurface {
                return [item(ps, width: max(120, colW - ps.widthInset))]
            }
            return []
        default:
            return []
        }
    }

    static func collectCodeSurfaces(for block: PreparedReaderBlock) -> [PreparedCodeSurface] {
        switch block.kind {
        case .codePlate(let plate):
            var out = [plate.codeSurface]
            if let o = plate.outputSurface { out.append(o) }
            return out
        case .imperativeContrast(let c):
            return [c.imperativeSurface, c.haskellSurface]
        case .derivationStep(let s):
            return [s.expressionSurface]
        case .pitfall(let p):
            var out: [PreparedCodeSurface] = []
            if let w = p.wrongSurface { out.append(w) }
            if let r = p.rightSurface { out.append(r) }
            return out
        case .reductionHandoff(let h):
            return h.expressionSurface.map { [$0] } ?? []
        case .ghcExtension(let ext):
            var out = [ext.example.codeSurface]
            if let o = ext.example.outputSurface { out.append(o) }
            return out
        case .deepInsight(let ins):
            guard let plate = ins.code else { return [] }
            var out = [plate.codeSurface]
            if let o = plate.outputSurface { out.append(o) }
            return out
        case .quiz(let q):
            return q.codeCheckSurface.map { [$0] } ?? []
        case .exercise(let ex):
            var out = [ex.solutionPlate.codeSurface]
            if let o = ex.solutionPlate.outputSurface { out.append(o) }
            return out
        default:
            return []
        }
    }

    static func collectAllProseItems(
        blocks: [PreparedReaderBlock],
        env: ReaderLayoutEnvironment
    ) -> [ReaderProseRasterCache.SurfaceWidthItem] {
        var result: [ReaderProseRasterCache.SurfaceWidthItem] = []
        result.reserveCapacity(blocks.count * 2)
        for block in blocks {
            result.append(contentsOf: collectProseItems(for: block, env: env))
        }
        return result
    }

    // MARK: - Exact Per-Block Height Computation

    static func codePlateMetrics(
        plate: PreparedCodePlate,
        columnWidth: CGFloat,
        fontScale: ReaderFontScale,
        allowsTypeQueryBadge: Bool
    ) -> ReaderCodePlateMetrics {
        let hasBadge = allowsTypeQueryBadge && plate.typeQuery != nil
        let hasHeader = (plate.title != nil) || hasBadge
        var headerH: CGFloat = 0
        if hasHeader {
            let titleFont = ReaderUIKitTypography.font(baseSize: 13, weight: .medium, scale: fontScale)
            let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: fontScale)
            let lineH = max(ceil(titleFont.lineHeight), ceil(badgeFont.lineHeight) + 6)
            headerH = lineH + 20 // 10pt top + 10pt bottom
        }

        let codeH = plate.codeSurface.totalHeight
        let hasFooter = (plate.outputSurface != nil) || (plate.descriptionSurface != nil) || (plate.description != nil)
        var footerH: CGFloat = 0
        var outputRowH: CGFloat = 0
        let descW = codePlateDescriptionProseWidth(columnWidth: columnWidth)
        let descBucket = ReaderProseRasterCache.quantizedWidthBucket(for: descW)
        var descH: CGFloat = 0

        let outLabelFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: fontScale)
        let outBadgeW = ceil(14 + 4 + ReaderUIKitTypography.measureSingleLineWidth("输出", font: outLabelFont))

        if hasFooter {
            var innerH: CGFloat = 0
            if let outSurf = plate.outputSurface {
                outputRowH = max(ceil(outLabelFont.lineHeight) + 4, outSurf.totalHeight)
                innerH += outputRowH
            }
            if let descSurf = plate.descriptionSurface {
                descH = ReaderProseRasterCache.shared.measuredHeight(for: descSurf, widthBucket: descBucket)
                if innerH > 0 { innerH += 7 }
                innerH += descH
            } else if let desc = plate.description {
                let fnFont = ReaderUIKitTypography.footnoteFont(scale: fontScale)
                let attr = ReaderUIKitTypography.nsAttributedString(
                    from: desc,
                    baseFont: fnFont,
                    baseColor: .label,
                    lineSpacing: 4.5 * fontScale.scaleMultiplier
                )
                descH = ReaderUIKitTypography.measureTextHeight(attr, maxWidth: descW)
                if innerH > 0 { innerH += 7 }
                innerH += descH
            }
            footerH = innerH + 24 // 12pt top + 12pt bottom
        }

        var totalH = codeH
        if hasHeader { totalH += headerH + 0.5 }
        if hasFooter { totalH += 0.5 + footerH }

        return ReaderCodePlateMetrics(
            totalHeight: ceil(totalH),
            hasHeader: hasHeader,
            headerHeight: ceil(headerH),
            codeSurfaceHeight: codeH,
            hasFooter: hasFooter,
            footerHeight: ceil(footerH),
            outputRowHeight: ceil(outputRowH),
            descriptionWidth: descW,
            descriptionWidthBucket: descBucket,
            descriptionHeight: ceil(descH),
            outputBadgeWidth: outBadgeW
        )
    }

    static func keyPointsMetrics(
        points: PreparedKeyPoints,
        columnWidth: CGFloat,
        fontScale: ReaderFontScale
    ) -> ReaderKeyPointsMetrics {
        let headerFont = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, scale: fontScale)
        let pillFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .semibold, scale: fontScale)
        let headerH = max(ceil(headerFont.lineHeight), ceil(pillFont.lineHeight) + 6, 22)

        let proseW = keyPointsProseWidth(columnWidth: columnWidth)
        let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: proseW)
        var rowHeights: [CGFloat] = []
        var proseHeights: [CGFloat] = []
        rowHeights.reserveCapacity(points.items.count)
        proseHeights.reserveCapacity(points.items.count)

        var rowsTotal: CGFloat = 0
        for (idx, item) in points.items.enumerated() {
            let pH = ReaderProseRasterCache.shared.measuredHeight(for: item.surface, widthBucket: bucket)
            let rowH = max(44, pH) + (keyPointsRowVerticalPad * 2)
            proseHeights.append(pH)
            rowHeights.append(rowH)
            if idx > 0 { rowsTotal += keyPointsRowSpacing }
            rowsTotal += rowH
        }

        let totalH = (keyPointsContentVertical * 2) + headerH + keyPointsHeaderSpacing + rowsTotal
        return ReaderKeyPointsMetrics(
            totalHeight: ceil(totalH),
            headerHeight: ceil(headerH),
            proseWidth: proseW,
            proseWidthBucket: bucket,
            rowHeights: rowHeights,
            proseHeights: proseHeights
        )
    }

    static func contrastPaneHeaderHeight(fontScale: ReaderFontScale) -> CGFloat {
        let labelFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: fontScale)
        return ceil(3 + 2.5 + 7 + max(14, ceil(labelFont.lineHeight)) + 9)
    }

    static func contrastPaneHeight(surface: PreparedCodeSurface, fontScale: ReaderFontScale) -> CGFloat {
        ceil(contrastPaneHeaderHeight(fontScale: fontScale) + 0.5 + surface.totalHeight)
    }

    static func pitfallStripHeaderHeight(fontScale: ReaderFontScale) -> CGFloat {
        let labelFont = ReaderUIKitTypography.codeFont(baseSize: 12, weight: .semibold, scale: fontScale)
        return ceil(max(15, labelFont.lineHeight))
    }

    static func pitfallStripHeight(surface: PreparedCodeSurface, fontScale: ReaderFontScale) -> CGFloat {
        ceil(14 + pitfallStripHeaderHeight(fontScale: fontScale) + 8 + surface.totalHeight + 14)
    }

    static func exactHeight(
        for block: PreparedReaderBlock,
        env: ReaderLayoutEnvironment,
        hostedHeightOverrides: [String: CGFloat]
    ) -> CGFloat {
        let colW = env.columnWidth(isBreakout: block.isBreakout)
        let scale = env.fontScale
        let ruleH: CGFloat = env.isHighContrast ? 1.0 : 0.5

        switch block.kind {
        case .topAnchor:
            return 1

        case .leadParagraph(let surface), .bodyParagraph(let surface):
            let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: colW)
            return ReaderProseRasterCache.shared.measuredHeight(for: surface, widthBucket: bucket)

        case .sectionHeading(let heading):
            let idxFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, weight: .bold, scale: scale)
            let metaH = ceil(idxFont.lineHeight)
            let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: colW)
            let titleH = ReaderProseRasterCache.shared.measuredHeight(for: heading.headingSurface, widthBucket: bucket)
            return ceil(metaH + 12 + titleH)

        case .codePlate(let plate):
            return codePlateMetrics(
                plate: plate,
                columnWidth: colW,
                fontScale: scale,
                allowsTypeQueryBadge: true
            ).totalHeight

        case .imperativeContrast(let c):
            let pillFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let pillW = ReaderUIKitTypography.measureSingleLineWidth("范式对照", font: pillFont) + 16
            let pillH = ceil(pillFont.lineHeight) + 6
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: c.title, baseFont: titleFont, baseColor: .label)
            let titleH = max(pillH, ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, colW - pillW - 10)))

            let impH = contrastPaneHeight(surface: c.imperativeSurface, fontScale: scale)
            let hsH = contrastPaneHeight(surface: c.haskellSurface, fontScale: scale)
            let panesH = env.isWideDetail ? max(impH, hsH) : (impH + 12 + hsH)

            let insightW = contrastInsightProseWidth(columnWidth: colW)
            let insightBucket = ReaderProseRasterCache.quantizedWidthBucket(for: insightW)
            let insightH = ReaderProseRasterCache.shared.measuredHeight(for: c.insightSurface, widthBucket: insightBucket) + 4

            return ceil(4 + ruleH + 18 + titleH + 18 + panesH + 18 + insightH + 18 + ruleH + 4)

        case .derivationHeader(let h):
            let pillFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let pillW = ReaderUIKitTypography.measureSingleLineWidth("等式推导", font: pillFont) + 16
            let pillH = ceil(pillFont.lineHeight) + 6
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: h.title, baseFont: titleFont, baseColor: .label)
            let titleH = max(pillH, ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, colW - pillW - 10)))
            return ceil(4 + ruleH + 18 + titleH)

        case .derivationStep(let step):
            let exprH = step.expressionSurface.totalHeight
            let noteW = derivationNoteProseWidth(columnWidth: colW)
            let noteBucket = ReaderProseRasterCache.quantizedWidthBucket(for: noteW)
            let noteH = ReaderProseRasterCache.shared.measuredHeight(for: step.noteSurface, widthBucket: noteBucket)
            let bodyH = exprH + 7 + noteH + (step.isLast ? 0 : 16)
            let tailH: CGFloat = step.isLast ? (18 + ruleH + 4) : 0
            return ceil(bodyH + tailH)

        case .pitfall(let p):
            let innerW = pitfallProseWidth(columnWidth: colW)
            let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let badgeW = 14 + 4 + ReaderUIKitTypography.measureSingleLineWidth("易错点", font: badgeFont)
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: p.title, baseFont: titleFont, baseColor: .label)
            let titleH = max(ceil(badgeFont.lineHeight), ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, innerW - badgeW - 8)))

            let bodyBucket = ReaderProseRasterCache.quantizedWidthBucket(for: innerW)
            let bodyH = ReaderProseRasterCache.shared.measuredHeight(for: p.bodySurface, widthBucket: bodyBucket)

            var stripsH: CGFloat = 0
            if let wrong = p.wrongSurface, let right = p.rightSurface {
                let wH = pitfallStripHeight(surface: wrong, fontScale: scale)
                let rH = pitfallStripHeight(surface: right, fontScale: scale)
                stripsH = 14 + (env.isWideDetail ? max(wH, rH) : (wH + 10 + rH))
            } else if let wrong = p.wrongSurface {
                stripsH = 14 + pitfallStripHeight(surface: wrong, fontScale: scale)
            } else if let right = p.rightSurface {
                stripsH = 14 + pitfallStripHeight(surface: right, fontScale: scale)
            }

            return ceil((pitfallContentVertical * 2) + titleH + 14 + bodyH + stripsH)

        case .keyPoints(let kp):
            return keyPointsMetrics(points: kp, columnWidth: colW, fontScale: scale).totalHeight

        case .monographDivision(_, let indexLabel, let title, let subtitle):
            let badgeFont = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, design: .serif, scale: scale)
            let badgeW = ReaderUIKitTypography.measureSingleLineWidth(indexLabel, font: badgeFont) + 14
            let badgeH = ceil(badgeFont.lineHeight) + 6
            let headFont = ReaderUIKitTypography.headingFont(scale: scale)
            let titleH = max(badgeH, ReaderUIKitTypography.measurePlainHeight(title, font: headFont, maxWidth: max(100, colW - badgeW - 12)))
            var total = ruleH + 10 + titleH
            if let subtitle, !subtitle.isEmpty {
                let capFont = ReaderUIKitTypography.captionFont(scale: scale)
                let subH = ReaderUIKitTypography.measurePlainHeight(
                    subtitle,
                    font: capFont,
                    maxWidth: colW,
                    lineSpacing: 4 * scale.scaleMultiplier
                )
                total += 10 + subH
            }
            return ceil(total)

        case .minorSubheading(let title):
            let subFont = ReaderUIKitTypography.subheadFont(scale: scale)
            return ceil(ReaderUIKitTypography.measurePlainHeight(title, font: subFont, maxWidth: max(100, colW - 24)))

        case .ghcExtension(let ext):
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let statusFont = ReaderUIKitTypography.codeFont(baseSize: 12, scale: scale)
            let statusW = ReaderUIKitTypography.measureSingleLineWidth("\(ext.status) · GHC \(ext.since)", font: statusFont)
            let headerH = max(
                ceil(statusFont.lineHeight),
                ReaderUIKitTypography.measurePlainHeight(ext.name, font: titleFont, maxWidth: max(100, colW - statusW - 12))
            )
            let pragmaFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, scale: scale)
            let pragmaH = ReaderUIKitTypography.measurePlainHeight(ext.pragma, font: pragmaFont, maxWidth: max(100, colW - 20)) + 10
            let summaryBucket = ReaderProseRasterCache.quantizedWidthBucket(for: colW)
            let summaryH = ReaderProseRasterCache.shared.measuredHeight(for: ext.summarySurface, widthBucket: summaryBucket)
            let plateH = codePlateMetrics(
                plate: ext.example,
                columnWidth: colW,
                fontScale: scale,
                allowsTypeQueryBadge: false
            ).totalHeight
            return ceil(headerH + 12 + pragmaH + 12 + summaryH + 12 + plateH + 16 + 0.5)

        case .deepInsight(let ins):
            let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let fnFont = ReaderUIKitTypography.footnoteFont(scale: scale)
            let metaH = max(ceil(badgeFont.lineHeight) + 6, ceil(fnFont.lineHeight))
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: ins.title, baseFont: titleFont, baseColor: .label)
            let titleH = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: colW)
            let bodyBucket = ReaderProseRasterCache.quantizedWidthBucket(for: colW)
            let bodyH = ReaderProseRasterCache.shared.measuredHeight(for: ins.bodySurface, widthBucket: bodyBucket)
            var codeH: CGFloat = 0
            if let plate = ins.code {
                codeH = 14 + codePlateMetrics(
                    plate: plate,
                    columnWidth: colW,
                    fontScale: scale,
                    allowsTypeQueryBadge: false
                ).totalHeight
            }
            return ceil(metaH + 12 + titleH + 12 + bodyH + codeH + 18 + 0.5)

        case .pitfallSummaryItem(let item):
            let rightW = pitfallSummaryProseWidth(columnWidth: colW)
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: item.title, baseFont: titleFont, baseColor: .label)
            let titleH = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: rightW)
            let detailBucket = ReaderProseRasterCache.quantizedWidthBucket(for: rightW)
            let detailH = ReaderProseRasterCache.shared.measuredHeight(for: item.detailSurface, widthBucket: detailBucket)
            return ceil(10 + titleH + 5 + detailH + 10 + 0.5)

        case .reductionHandoff(let handoff):
            let innerW = max(120, colW - (bridgeRailLeading + bridgeRailWidth + bridgeContentLeading + bridgeContentTrailing))
            let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let topH = max(16, ceil(badgeFont.lineHeight))
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleAttr = ReaderUIKitTypography.nsAttributedString(from: handoff.title, baseFont: titleFont, baseColor: .label)
            var textBlockH = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: innerW)
            if let tagline = handoff.tagline {
                let capFont = ReaderUIKitTypography.captionFont(scale: scale)
                let tagAttr = ReaderUIKitTypography.nsAttributedString(
                    from: tagline,
                    baseFont: capFont,
                    baseColor: .label,
                    lineSpacing: 5 * scale.scaleMultiplier
                )
                textBlockH += 6 + ReaderUIKitTypography.measureTextHeight(tagAttr, maxWidth: innerW)
            }
            let exprH: CGFloat = handoff.expressionSurface.map { 14 + $0.totalHeight + 22 } ?? 0
            let ctaH: CGFloat = 44
            return ceil(18 + topH + 14 + textBlockH + exprH + 14 + ctaH + 18)

        case .playgroundBridge(let bridge):
            let innerW = max(120, colW - (bridgeRailLeading + bridgeRailWidth + bridgeContentLeading + bridgeContentTrailing))
            let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: scale)
            let topH = max(16, ceil(badgeFont.lineHeight))
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: scale)
            let titleH = ReaderUIKitTypography.measurePlainHeight(bridge.title, font: titleFont, maxWidth: innerW)
            let capFont = ReaderUIKitTypography.captionFont(scale: scale)
            let descH = ReaderUIKitTypography.measurePlainHeight(
                bridge.description,
                font: capFont,
                maxWidth: innerW,
                lineSpacing: 4.5 * scale.scaleMultiplier
            )
            let sampleFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, scale: scale)
            let ctaFont = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, scale: scale)
            let ctaW = ceil(16 + ReaderUIKitTypography.measureSingleLineWidth(bridge.ctaLabel, font: ctaFont) + 6 + 13 + 16)
            let isSideBySide = env.isWideDetail && scale != .large
            let bottomH: CGFloat
            if isSideBySide {
                let singleSampleH = ceil(sampleFont.lineHeight) + 18
                bottomH = max(singleSampleH, 40)
            } else {
                let sampleW = max(100, innerW - 24)
                let sampleAttr = ReaderUIKitTypography.nsAttributedString(
                    from: bridge.highlightedSample,
                    baseFont: sampleFont,
                    baseColor: .label,
                    lineSpacing: 3,
                    preserveSyntaxColors: true
                )
                let plateH = ReaderUIKitTypography.measureTextHeight(sampleAttr, maxWidth: sampleW) + 18
                bottomH = plateH + 10 + 40
            }
            _ = ctaW
            return ceil(16 + topH + 12 + titleH + 5 + descH + 12 + bottomH + 16)

        case .opener, .conceptMedia, .crossLinks, .takeaways, .quizzesHeader, .quiz, .exercise, .notes, .footer:
            if let overrideH = hostedHeightOverrides[block.id], overrideH > 1 {
                return ceil(overrideH)
            }
            return block.estimatedHeight
        }
    }
}

// MARK: - Custom O(1)/O(log N) Precomputed-Frame Monograph Layout (Zero Self-Sizing Jitter!)

final class ReaderMonographLayout: UICollectionViewLayout {
    private var blocks: [PreparedReaderBlock] = []
    private var layoutEnv: ReaderLayoutEnvironment?
    private var hostedHeightOverrides: [String: CGFloat] = [:]

    private(set) var itemFrames: [CGRect] = []
    private var cachedAttributes: [UICollectionViewLayoutAttributes] = []
    private(set) var totalContentHeight: CGFloat = 0
    private var lastPreparedWidth: CGFloat = 0

    func update(
        blocks: [PreparedReaderBlock],
        environment: ReaderLayoutEnvironment,
        hostedHeightOverrides: [String: CGFloat]
    ) {
        self.blocks = blocks
        self.layoutEnv = environment
        self.hostedHeightOverrides = hostedHeightOverrides
        rebuildGeometry()
    }

    struct HeightUpdateResult {
        let changed: Bool
        let oldFrame: CGRect
        let delta: CGFloat
    }

    /// O(N - idx) incremental height shift for hosted interactive cells (Quiz debrief, Exercise blank-fill,
    /// Opener goals) when `.onGeometryChange` reports a settled height delta (`> 1pt`).
    /// Allocates fresh `UICollectionViewLayoutAttributes` instances for all shifted items (NEVER mutating
    /// previously returned instances in-place) so UIKit reliably applies every new frame with 0pt overlap.
    @discardableResult
    func updateHeight(at index: Int, forBlockId blockId: String, to newHeight: CGFloat) -> HeightUpdateResult {
        let clampedH = max(1, ceil(newHeight))
        hostedHeightOverrides[blockId] = clampedH

        guard index >= 0, index < itemFrames.count else {
            return HeightUpdateResult(changed: false, oldFrame: .zero, delta: 0)
        }
        let oldFrame = itemFrames[index]
        let delta = clampedH - oldFrame.height
        guard abs(delta) > 1.0 else {
            return HeightUpdateResult(changed: false, oldFrame: oldFrame, delta: 0)
        }

        itemFrames[index].size.height = clampedH
        let updatedTargetAttr = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: index, section: 0))
        updatedTargetAttr.frame = itemFrames[index]
        cachedAttributes[index] = updatedTargetAttr

        if index + 1 < itemFrames.count {
            for i in (index + 1)..<itemFrames.count {
                itemFrames[i].origin.y += delta
                let shiftedAttr = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
                shiftedAttr.frame = itemFrames[i]
                cachedAttributes[i] = shiftedAttr
            }
        }
        totalContentHeight = max(0, totalContentHeight + delta)
        return HeightUpdateResult(changed: true, oldFrame: oldFrame, delta: delta)
    }

    func blockFrame(at index: Int) -> CGRect? {
        guard index >= 0, index < itemFrames.count else { return nil }
        return itemFrames[index]
    }

    func blockOriginY(at index: Int) -> CGFloat? {
        guard index >= 0, index < itemFrames.count else { return nil }
        return itemFrames[index].minY
    }

    func topVisibleAnchor(forOffsetY offsetY: CGFloat) -> (blockId: String, localOffsetY: CGFloat)? {
        guard !itemFrames.isEmpty, itemFrames.count == blocks.count else { return nil }
        let idx = lowerBoundIndex(forY: offsetY)
        let clamped = min(max(idx, 0), blocks.count - 1)
        let frame = itemFrames[clamped]
        return (blocks[clamped].id, max(0, offsetY - frame.minY))
    }

    private func rebuildGeometry() {
        guard let env = layoutEnv, env.viewportWidth > 1 else {
            itemFrames.removeAll(keepingCapacity: true)
            cachedAttributes.removeAll(keepingCapacity: true)
            totalContentHeight = 0
            lastPreparedWidth = 0
            return
        }

        lastPreparedWidth = env.viewportWidth
        let count = blocks.count
        itemFrames.removeAll(keepingCapacity: true)
        cachedAttributes.removeAll(keepingCapacity: true)
        itemFrames.reserveCapacity(count)
        cachedAttributes.reserveCapacity(count)

        var cursorY: CGFloat = env.topContentPadding
        for i in 0..<count {
            let block = blocks[i]
            cursorY += block.topSpacing
            let colW = env.columnWidth(isBreakout: block.isBreakout)
            let originX = env.columnOriginX(isBreakout: block.isBreakout)
            let h = ReaderBlockMetrics.exactHeight(
                for: block,
                env: env,
                hostedHeightOverrides: hostedHeightOverrides
            )
            let frame = CGRect(x: originX, y: cursorY, width: colW, height: h)
            itemFrames.append(frame)

            let attr = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
            attr.frame = frame
            cachedAttributes.append(attr)

            cursorY += h
        }
        totalContentHeight = ceil(cursorY + env.bottomContentPadding)
    }

    override func prepare() {
        super.prepare()
        guard let cv = collectionView, cv.bounds.width > 1 else { return }
        if abs(cv.bounds.width - lastPreparedWidth) > 0.5, let env = layoutEnv {
            let updatedEnv = ReaderLayoutEnvironment(
                viewportWidth: cv.bounds.width,
                proseMaxWidth: EditorialMetrics.adaptiveReadingWidth(for: cv.bounds.width),
                breakoutMaxWidth: min(
                    EditorialMetrics.adaptiveReadingWidth(for: cv.bounds.width) + 116,
                    EditorialMetrics.breakoutMaxWidth
                ),
                isRegularWidth: env.isRegularWidth,
                isWideDetail: cv.bounds.width >= 740,
                fontScale: env.fontScale,
                isHighContrast: env.isHighContrast
            )
            self.layoutEnv = updatedEnv
            rebuildGeometry()
        } else if itemFrames.count != blocks.count {
            rebuildGeometry()
        }
    }

    override var collectionViewContentSize: CGSize {
        let w = collectionView?.bounds.width ?? lastPreparedWidth
        return CGSize(width: max(0, w), height: totalContentHeight)
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard !cachedAttributes.isEmpty else { return nil }
        let startIdx = lowerBoundIndex(forY: rect.minY)
        guard startIdx < cachedAttributes.count else { return [] }

        var visible: [UICollectionViewLayoutAttributes] = []
        visible.reserveCapacity(12)
        for i in startIdx..<cachedAttributes.count {
            let frame = itemFrames[i]
            if frame.minY > rect.maxY {
                break
            }
            if frame.maxY >= rect.minY,
               let copied = cachedAttributes[i].copy() as? UICollectionViewLayoutAttributes {
                visible.append(copied)
            }
        }
        return visible
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.section == 0,
              indexPath.item >= 0,
              indexPath.item < cachedAttributes.count else {
            return nil
        }
        return cachedAttributes[indexPath.item].copy() as? UICollectionViewLayoutAttributes
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        abs(newBounds.width - lastPreparedWidth) > 0.5
    }

    /// Binary search for the first block whose `maxY >= targetY` in O(log N).
    private func lowerBoundIndex(forY targetY: CGFloat) -> Int {
        var lo = 0
        var hi = itemFrames.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if itemFrames[mid].maxY < targetY {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo
    }
}
