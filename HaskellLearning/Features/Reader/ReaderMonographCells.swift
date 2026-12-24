import QuartzCore
import SwiftUI
import UIKit

// MARK: - Shared Pure-UIKit Render Context & Base Cell (Zero Auto Layout, Zero CAShapeLayer Masks)

struct ReaderCellRenderContext {
    let env: ReaderLayoutEnvironment
    let isDark: Bool
    let isHighContrast: Bool
    let scale: CGFloat
    let reduceMotion: Bool

    var colors: EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    var accentForeground: UIColor {
        isDark ? colors.canvas : .white
    }

    var hairlineWidth: CGFloat {
        isHighContrast ? 1.25 : 0.5
    }

    var ruleHeight: CGFloat {
        isHighContrast ? 1.0 : 0.5
    }
}

/// Base class for all pure-UIKit recycled monograph cells:
/// - O(1) `preferredLayoutAttributesFitting` (zero self-sizing invalidation)
/// - `shouldGroupAccessibilityChildren = false` for seamless VoiceOver line-by-line swiping
/// - Native iOS 17 `registerForTraitChanges` for instant 1-frame Light <-> Dark & High Contrast updates
class ReaderBaseMonographCell: UICollectionViewCell {
    var currentIsDark: Bool = false
    var currentIsHighContrast: Bool = false
    var currentScale: CGFloat = 2.0
    var currentFontScale: ReaderFontScale = .standard

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        shouldGroupAccessibilityChildren = false

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: ReaderBaseMonographCell, previousTraitCollection: UITraitCollection) in
            let isLiveToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            guard isLiveToggle else { return }
            let nextDark = (self.traitCollection.userInterfaceStyle == .dark)
            let nextHC = (self.traitCollection.accessibilityContrast == .high)
            self.currentIsDark = nextDark
            self.currentIsHighContrast = nextHC
            let colors = EditorialRasterColors.resolve(isDark: nextDark, isHighContrast: nextHC)
            self.applyThemeColors(colors, isDark: nextDark, isHighContrast: nextHC)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        layoutAttributes
    }

    func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {}
}

// MARK: - Helper: Crisp Rounded Pill Label & Native Quiet-Press Button

private final class ReaderPillLabelView: UIView {
    let label = UILabel()
    private var horizontalPad: CGFloat = 8
    private var verticalPad: CGFloat = 3
    private var isCapsule: Bool = true

    init(horizontalPad: CGFloat = 8, verticalPad: CGFloat = 3, isCapsule: Bool = true) {
        self.horizontalPad = horizontalPad
        self.verticalPad = verticalPad
        self.isCapsule = isCapsule
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerCurve = .continuous
        label.numberOfLines = 1
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setStyle(
        text: String,
        font: UIFont,
        textColor: UIColor,
        fillColor: UIColor,
        borderColor: UIColor,
        borderWidth: CGFloat = 0.5,
        cornerRadius: CGFloat = StudioRadius.xs
    ) {
        if label.text != text { label.text = text }
        label.font = font
        label.textColor = textColor
        backgroundColor = fillColor
        layer.borderColor = borderColor.cgColor
        layer.borderWidth = borderWidth
        if !isCapsule {
            layer.cornerRadius = cornerRadius
        }
    }

    func intrinsicPillSize() -> CGSize {
        let textW = ReaderUIKitTypography.measureSingleLineWidth(label.text ?? "", font: label.font)
        let textH = ceil(label.font.lineHeight)
        return CGSize(width: ceil(textW + horizontalPad * 2), height: ceil(textH + verticalPad * 2))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if isCapsule {
            layer.cornerRadius = bounds.height * 0.5
        }
        label.frame = bounds.insetBy(dx: horizontalPad, dy: verticalPad)
    }
}

private final class ReaderQuietUIButton: UIButton {
    var pressedAlpha: CGFloat = 0.76

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? pressedAlpha : 1.0
        }
    }
}

// MARK: - 1. ReaderSpacerCell (.topAnchor)

final class ReaderSpacerCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.spacer"

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }
}

// MARK: - 2. ReaderProseCell (.leadParagraph, .bodyParagraph)

final class ReaderProseCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.prose"

    private let proseView = MonographProseSurfaceUIView(frame: .zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(proseView)
    }

    func configure(
        surface: PreparedProseSurface,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: columnWidth)
        proseView.configure(
            surface: surface,
            widthBucket: bucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        proseView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        proseView.frame = contentView.bounds
    }
}

// MARK: - 3. ReaderSectionHeadingCell (.sectionHeading)

final class ReaderSectionHeadingCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.sectionHeading"

    private let indexLabel = UILabel()
    private let accentRuleLayer = CALayer()
    private let structuralRuleLayer = CALayer()
    private let highlightBarLayer = CALayer()
    private let proseView = MonographProseSurfaceUIView(frame: .zero)

    private(set) var currentSectionId: String = ""
    private var metaRowHeight: CGFloat = 18

    override init(frame: CGRect) {
        super.init(frame: frame)
        indexLabel.numberOfLines = 1
        indexLabel.isAccessibilityElement = false
        contentView.addSubview(indexLabel)

        contentView.layer.addSublayer(accentRuleLayer)
        contentView.layer.addSublayer(structuralRuleLayer)

        highlightBarLayer.cornerRadius = 1.25
        highlightBarLayer.cornerCurve = .continuous
        highlightBarLayer.anchorPoint = CGPoint(x: 0, y: 0.5)
        highlightBarLayer.opacity = 0
        contentView.layer.addSublayer(highlightBarLayer)

        contentView.addSubview(proseView)
    }

    func configure(
        heading: PreparedSectionHeading,
        columnWidth: CGFloat,
        isHighlighted: Bool,
        context: ReaderCellRenderContext
    ) {
        currentSectionId = heading.sectionId
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let idxFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, weight: .bold, scale: context.env.fontScale)
        indexLabel.font = idxFont
        indexLabel.attributedText = NSAttributedString(
            string: heading.indexLabel,
            attributes: [.font: idxFont, .kern: 0.6]
        )
        metaRowHeight = ceil(idxFont.lineHeight)

        let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: columnWidth)
        proseView.configure(
            surface: heading.headingSurface,
            widthBucket: bucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )
        proseView.accessibilityTraits = [.staticText, .header]

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        if isHighlighted {
            pulseHighlight(reduceMotion: context.reduceMotion)
        } else {
            clearHighlightImmediate()
        }
        setNeedsLayout()
    }

    func pulseHighlight(reduceMotion: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightBarLayer.removeAllAnimations()
        highlightBarLayer.opacity = 1.0
        highlightBarLayer.transform = CATransform3DIdentity
        CATransaction.commit()

        if !reduceMotion {
            let scaleAnim = CABasicAnimation(keyPath: "transform.scale.x")
            scaleAnim.fromValue = 0.32
            scaleAnim.toValue = 1.0
            scaleAnim.duration = 0.32
            scaleAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
            highlightBarLayer.add(scaleAnim, forKey: "sectionPulseScale")
        }

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0.0, 1.0, 1.0, 0.0]
        fade.keyTimes = [0.0, 0.14, 0.80, 1.0]
        fade.duration = 1.15
        fade.isRemovedOnCompletion = false
        fade.fillMode = .forwards
        highlightBarLayer.add(fade, forKey: "sectionPulseOpacity")
    }

    func clearHighlightImmediate() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightBarLayer.removeAllAnimations()
        highlightBarLayer.opacity = 0
        CATransaction.commit()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        indexLabel.textColor = colors.accent
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRuleLayer.backgroundColor = colors.accent.withAlphaComponent(isHighContrast ? 0.95 : 0.72).cgColor
        structuralRuleLayer.backgroundColor = colors.structuralRule.cgColor
        highlightBarLayer.backgroundColor = colors.accent.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentSectionId = ""
        clearHighlightImmediate()
        proseView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let idxW = ceil(ReaderUIKitTypography.measureSingleLineWidth(indexLabel.text ?? "", font: indexLabel.font) + 4)
        indexLabel.frame = CGRect(x: 0, y: 0, width: idxW, height: metaRowHeight)

        let ruleStartX = idxW + 10
        let ruleMidY = floor(metaRowHeight * 0.5)
        let ruleH: CGFloat = currentIsHighContrast ? 1.0 : 0.5

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRuleLayer.frame = CGRect(x: ruleStartX, y: ruleMidY - 0.75, width: 22, height: 1.5)
        structuralRuleLayer.frame = CGRect(
            x: ruleStartX + 22,
            y: ruleMidY - ruleH * 0.5,
            width: max(0, w - (ruleStartX + 22)),
            height: ruleH
        )
        highlightBarLayer.bounds = CGRect(x: 0, y: 0, width: min(68, max(22, w - ruleStartX)), height: 2.5)
        highlightBarLayer.position = CGPoint(x: ruleStartX, y: ruleMidY)
        CATransaction.commit()

        let proseY = metaRowHeight + 12
        proseView.frame = CGRect(x: 0, y: proseY, width: w, height: max(0, contentView.bounds.height - proseY))
    }
}

// MARK: - Reusable Pure-UIKit CodePlate Container (Used by CodePlateCell, GhcExtensionCell & DeepInsightCell)

final class ReaderCodePlateContainerView: UIView {
    private let headerBgView = UIView()
    private let titleLabel = UILabel()
    private let typeQueryButton = ReaderQuietUIButton(type: .custom)
    private let headerDivider = CALayer()

    private let codeSurfaceView = MonographCodeSurfaceUIView(frame: .zero)

    private let footerDivider = CALayer()
    private let footerBgView = UIView()
    private let outputIconView = UIImageView()
    private let outputTitleLabel = UILabel()
    private let outputCodeView = MonographCodeSurfaceUIView(frame: .zero)
    private let descriptionProseView = MonographProseSurfaceUIView(frame: .zero)
    private let descriptionFallbackLabel = UILabel()

    private var currentPlate: PreparedCodePlate?
    private var currentMetrics: ReaderCodePlateMetrics?
    private var currentTypeQuery: String?
    private var onLookupTypeQuery: ((String) -> Void)?
    private var currentIsDark: Bool = false
    private var currentIsHighContrast: Bool = false
    private var currentFontScale: ReaderFontScale = .standard

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = StudioRadius.md
        layer.cornerCurve = .continuous
        shouldGroupAccessibilityChildren = false

        addSubview(headerBgView)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        headerBgView.addSubview(titleLabel)

        typeQueryButton.layer.cornerCurve = .continuous
        typeQueryButton.layer.borderWidth = 0.5
        typeQueryButton.titleLabel?.numberOfLines = 1
        typeQueryButton.addTarget(self, action: #selector(handleTypeQueryTap), for: .touchUpInside)
        headerBgView.addSubview(typeQueryButton)

        layer.addSublayer(headerDivider)
        addSubview(codeSurfaceView)
        layer.addSublayer(footerDivider)

        addSubview(footerBgView)
        let symCfg = UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        outputIconView.image = UIImage(systemName: "arrow.turn.down.right", withConfiguration: symCfg)
        outputIconView.contentMode = .scaleAspectFit
        outputIconView.isAccessibilityElement = false
        footerBgView.addSubview(outputIconView)

        outputTitleLabel.text = "输出"
        outputTitleLabel.numberOfLines = 1
        footerBgView.addSubview(outputTitleLabel)
        footerBgView.addSubview(outputCodeView)
        footerBgView.addSubview(descriptionProseView)

        descriptionFallbackLabel.numberOfLines = 0
        footerBgView.addSubview(descriptionFallbackLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        plate: PreparedCodePlate,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext,
        onLookupTypeQuery: ((String) -> Void)?
    ) {
        currentPlate = plate
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentFontScale = context.env.fontScale
        self.onLookupTypeQuery = onLookupTypeQuery
        let resolvedQuery = (onLookupTypeQuery != nil) ? plate.typeQuery : nil
        currentTypeQuery = resolvedQuery

        let metrics = ReaderBlockMetrics.codePlateMetrics(
            plate: plate,
            columnWidth: columnWidth,
            fontScale: context.env.fontScale,
            allowsTypeQueryBadge: onLookupTypeQuery != nil
        )
        currentMetrics = metrics

        headerBgView.isHidden = !metrics.hasHeader
        headerDivider.isHidden = !metrics.hasHeader
        if metrics.hasHeader {
            if let title = plate.title {
                titleLabel.isHidden = false
                let titleFont = ReaderUIKitTypography.font(baseSize: 13, weight: .medium, scale: context.env.fontScale)
                titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                    from: title,
                    baseFont: titleFont,
                    baseColor: context.colors.secondaryInk,
                    inlineCodeColor: context.colors.inlineCodeInk
                )
            } else {
                titleLabel.isHidden = true
                titleLabel.attributedText = nil
            }

            if let query = resolvedQuery {
                typeQueryButton.isHidden = false
                let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
                typeQueryButton.setTitle("λ 类型查询", for: .normal)
                typeQueryButton.titleLabel?.font = badgeFont
                typeQueryButton.accessibilityLabel = "在 Hackage 中查询 \(query) 的类型签名"
                typeQueryButton.accessibilityHint = "轻点跳转至 Hackage 速查对应签名"
            } else {
                typeQueryButton.isHidden = true
            }
        }

        codeSurfaceView.configure(
            surface: plate.codeSurface,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        footerBgView.isHidden = !metrics.hasFooter
        footerDivider.isHidden = !metrics.hasFooter
        if metrics.hasFooter {
            if let outSurf = plate.outputSurface {
                outputIconView.isHidden = false
                outputTitleLabel.isHidden = false
                outputCodeView.isHidden = false
                outputTitleLabel.font = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
                outputCodeView.configure(
                    surface: outSurf,
                    isDark: context.isDark,
                    isHighContrast: context.isHighContrast,
                    scale: context.scale
                )
            } else {
                outputIconView.isHidden = true
                outputTitleLabel.isHidden = true
                outputCodeView.isHidden = true
                outputCodeView.prepareForReuse()
            }

            if let descSurf = plate.descriptionSurface {
                descriptionProseView.isHidden = false
                descriptionFallbackLabel.isHidden = true
                descriptionProseView.configure(
                    surface: descSurf,
                    widthBucket: metrics.descriptionWidthBucket,
                    isDark: context.isDark,
                    isHighContrast: context.isHighContrast,
                    scale: context.scale
                )
            } else if let desc = plate.description {
                descriptionProseView.isHidden = true
                descriptionProseView.prepareForReuse()
                descriptionFallbackLabel.isHidden = false
                let fnFont = ReaderUIKitTypography.footnoteFont(scale: context.env.fontScale)
                descriptionFallbackLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                    from: desc,
                    baseFont: fnFont,
                    baseColor: context.colors.codeMuted,
                    inlineCodeColor: context.colors.inlineCodeInk,
                    lineSpacing: 4.5 * context.env.fontScale.scaleMultiplier
                )
            } else {
                descriptionProseView.isHidden = true
                descriptionFallbackLabel.isHidden = true
            }
        } else {
            outputCodeView.prepareForReuse()
            descriptionProseView.prepareForReuse()
        }

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        currentIsDark = isDark
        currentIsHighContrast = isHighContrast
        backgroundColor = colors.codeWell
        layer.borderWidth = isHighContrast ? 1.25 : 0.5
        layer.borderColor = colors.hairline.cgColor
        headerBgView.backgroundColor = colors.codeHeader
        footerBgView.backgroundColor = colors.codeHeader
        outputIconView.tintColor = colors.jade
        outputTitleLabel.textColor = colors.jade

        typeQueryButton.setTitleColor(colors.accent, for: .normal)
        typeQueryButton.backgroundColor = colors.accentTint
        typeQueryButton.layer.borderColor = colors.accent.withAlphaComponent(0.24).cgColor

        if let title = currentPlate?.title, !titleLabel.isHidden {
            let titleFont = ReaderUIKitTypography.font(baseSize: 13, weight: .medium, scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: title,
                baseFont: titleFont,
                baseColor: colors.secondaryInk,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        if let desc = currentPlate?.description, currentPlate?.descriptionSurface == nil, !descriptionFallbackLabel.isHidden {
            let fnFont = ReaderUIKitTypography.footnoteFont(scale: currentFontScale)
            descriptionFallbackLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: desc,
                baseFont: fnFont,
                baseColor: colors.codeMuted,
                inlineCodeColor: colors.inlineCodeInk,
                lineSpacing: 4.5 * currentFontScale.scaleMultiplier
            )
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        headerDivider.backgroundColor = colors.hairline.cgColor
        footerDivider.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    func prepareForReuse() {
        currentPlate = nil
        currentMetrics = nil
        currentTypeQuery = nil
        onLookupTypeQuery = nil
        codeSurfaceView.prepareForReuse()
        outputCodeView.prepareForReuse()
        descriptionProseView.prepareForReuse()
    }

    @objc private func handleTypeQueryTap() {
        guard let query = currentTypeQuery else { return }
        StudioHaptics.selection()
        onLookupTypeQuery?(query)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let metrics = currentMetrics else { return }
        let w = bounds.width
        var y: CGFloat = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if metrics.hasHeader {
            headerBgView.frame = CGRect(x: 0, y: y, width: w, height: metrics.headerHeight)
            var trailingLimit = w - 16
            if !typeQueryButton.isHidden, let font = typeQueryButton.titleLabel?.font {
                let btnW = ceil(ReaderUIKitTypography.measureSingleLineWidth("λ 类型查询", font: font) + 16)
                let btnH = ceil(font.lineHeight + 6)
                let btnY = floor((metrics.headerHeight - btnH) * 0.5)
                typeQueryButton.frame = CGRect(x: w - 16 - btnW, y: btnY, width: btnW, height: btnH)
                typeQueryButton.layer.cornerRadius = btnH * 0.5
                trailingLimit = typeQueryButton.frame.minX - 8
            }
            if !titleLabel.isHidden {
                titleLabel.frame = CGRect(x: 16, y: 0, width: max(20, trailingLimit - 16), height: metrics.headerHeight)
            }
            y += metrics.headerHeight
            headerDivider.frame = CGRect(x: 0, y: y, width: w, height: 0.5)
            y += 0.5
        }

        codeSurfaceView.frame = CGRect(x: 0, y: y, width: w, height: metrics.codeSurfaceHeight)
        y += metrics.codeSurfaceHeight

        if metrics.hasFooter {
            footerDivider.frame = CGRect(x: 0, y: y, width: w, height: 0.5)
            y += 0.5
            footerBgView.frame = CGRect(x: 0, y: y, width: w, height: max(0, bounds.height - y))

            var fy: CGFloat = 12
            if !outputCodeView.isHidden {
                let badgeLabelH = ceil(outputTitleLabel.font.lineHeight)
                outputIconView.frame = CGRect(x: 16, y: fy + 3, width: 12, height: 12)
                outputTitleLabel.frame = CGRect(
                    x: 32,
                    y: fy + 2,
                    width: max(24, metrics.outputBadgeWidth - 16),
                    height: badgeLabelH
                )
                let codeX = 16 + metrics.outputBadgeWidth + 10
                outputCodeView.frame = CGRect(
                    x: codeX,
                    y: fy,
                    width: max(20, w - codeX - 16),
                    height: currentPlate?.outputSurface?.totalHeight ?? metrics.outputRowHeight
                )
                fy += metrics.outputRowHeight
                if !descriptionProseView.isHidden || !descriptionFallbackLabel.isHidden {
                    fy += 7
                }
            }

            if !descriptionProseView.isHidden {
                descriptionProseView.frame = CGRect(x: 16, y: fy, width: max(20, w - 32), height: metrics.descriptionHeight)
            } else if !descriptionFallbackLabel.isHidden {
                descriptionFallbackLabel.frame = CGRect(x: 16, y: fy, width: max(20, w - 32), height: metrics.descriptionHeight)
            }
        }

        CATransaction.commit()
    }
}

// MARK: - 4. ReaderCodePlateCell (.codePlate)

final class ReaderCodePlateCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.codePlate"

    private let plateView = ReaderCodePlateContainerView(frame: .zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(plateView)
    }

    func configure(
        plate: PreparedCodePlate,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext,
        actionRouter: ReaderBlockActionRouter
    ) {
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        plateView.configure(
            plate: plate,
            columnWidth: columnWidth,
            context: context,
            onLookupTypeQuery: { [weak actionRouter] query in
                actionRouter?.lookupTypeQuery(query)
            }
        )
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        plateView.applyThemeColors(colors, isDark: isDark, isHighContrast: isHighContrast)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        plateView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        plateView.frame = contentView.bounds
    }
}

// MARK: - 5. ReaderContrastCell (.imperativeContrast)

private final class ReaderContrastPaneView: UIView {
    private let headerBg = UIView()
    private let topAccentBar = CALayer()
    private let iconView = UIImageView()
    private let label = UILabel()
    private let divider = CALayer()
    private let codeView = MonographCodeSurfaceUIView(frame: .zero)

    private var isVermilion: Bool = false
    private var headerHeight: CGFloat = 34
    private var codeHeight: CGFloat = 40

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = StudioRadius.md
        layer.cornerCurve = .continuous
        shouldGroupAccessibilityChildren = false

        addSubview(headerBg)
        topAccentBar.cornerRadius = 1.25
        topAccentBar.cornerCurve = .continuous
        headerBg.layer.addSublayer(topAccentBar)

        iconView.contentMode = .scaleAspectFit
        iconView.isAccessibilityElement = false
        headerBg.addSubview(iconView)

        label.numberOfLines = 1
        headerBg.addSubview(label)

        layer.addSublayer(divider)
        addSubview(codeView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        title: String,
        systemIcon: String,
        surface: PreparedCodeSurface,
        isVermilion: Bool,
        context: ReaderCellRenderContext
    ) {
        self.isVermilion = isVermilion
        headerHeight = ReaderBlockMetrics.contrastPaneHeaderHeight(fontScale: context.env.fontScale)
        codeHeight = surface.totalHeight

        let symCfg = UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        iconView.image = UIImage(systemName: systemIcon, withConfiguration: symCfg)
        label.text = title
        label.font = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)

        codeView.configure(
            surface: surface,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )
        applyThemeColors(context.colors, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    func applyThemeColors(_ colors: EditorialRasterColors, isHighContrast: Bool) {
        let accent = isVermilion ? colors.pitfallAccent : colors.jade
        backgroundColor = colors.codeWell
        layer.borderWidth = isHighContrast ? 1.25 : 0.5
        layer.borderColor = colors.hairline.cgColor
        headerBg.backgroundColor = colors.codeHeader
        iconView.tintColor = accent
        label.textColor = accent
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topAccentBar.backgroundColor = accent.cgColor
        divider.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    func prepareForReuse() {
        codeView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        headerBg.frame = CGRect(x: 0, y: 0, width: w, height: headerHeight)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topAccentBar.frame = CGRect(x: 10, y: 3, width: max(0, w - 20), height: 2.5)
        divider.frame = CGRect(x: 0, y: headerHeight, width: w, height: 0.5)
        CATransaction.commit()

        let rowY: CGFloat = 3 + 2.5 + 7
        let rowH = max(14, ceil(label.font.lineHeight))
        iconView.frame = CGRect(x: 14, y: rowY + (rowH - 12) * 0.5, width: 12, height: 12)
        label.frame = CGRect(x: 32, y: rowY, width: max(20, w - 46), height: rowH)
        codeView.frame = CGRect(x: 0, y: headerHeight + 0.5, width: w, height: max(0, bounds.height - (headerHeight + 0.5)))
    }
}

final class ReaderContrastCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.contrast"

    private let topRule = CALayer()
    private let pillView = ReaderPillLabelView(horizontalPad: 8, verticalPad: 3, isCapsule: true)
    private let titleLabel = UILabel()
    private let imperativePane = ReaderContrastPaneView(frame: .zero)
    private let haskellPane = ReaderContrastPaneView(frame: .zero)
    private let insightRail = CALayer()
    private let insightView = MonographProseSurfaceUIView(frame: .zero)
    private let bottomRule = CALayer()

    private var currentContrast: PreparedContrast?
    private var isWideDetail: Bool = true
    private var pillSize: CGSize = .zero
    private var titleHeight: CGFloat = 22
    private var imperativePaneHeight: CGFloat = 80
    private var haskellPaneHeight: CGFloat = 80
    private var insightHeight: CGFloat = 40

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.addSublayer(topRule)
        contentView.addSubview(pillView)
        titleLabel.numberOfLines = 0
        contentView.addSubview(titleLabel)
        contentView.addSubview(imperativePane)
        contentView.addSubview(haskellPane)
        contentView.layer.addSublayer(insightRail)
        contentView.addSubview(insightView)
        contentView.layer.addSublayer(bottomRule)
    }

    func configure(
        contrast: PreparedContrast,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentContrast = contrast
        isWideDetail = context.env.isWideDetail
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let pillFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        pillView.setStyle(
            text: "范式对照",
            font: pillFont,
            textColor: context.colors.secondaryInk,
            fillColor: context.colors.linen,
            borderColor: context.colors.hairline
        )
        pillSize = pillView.intrinsicPillSize()

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: contrast.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = max(
            pillSize.height,
            ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, columnWidth - pillSize.width - 10))
        )

        imperativePaneHeight = ReaderBlockMetrics.contrastPaneHeight(surface: contrast.imperativeSurface, fontScale: context.env.fontScale)
        haskellPaneHeight = ReaderBlockMetrics.contrastPaneHeight(surface: contrast.haskellSurface, fontScale: context.env.fontScale)

        imperativePane.configure(
            title: contrast.imperativeLabel,
            systemIcon: "arrow.triangle.2.circlepath",
            surface: contrast.imperativeSurface,
            isVermilion: true,
            context: context
        )
        haskellPane.configure(
            title: "Haskell 纯函数式",
            systemIcon: "checkmark.seal.fill",
            surface: contrast.haskellSurface,
            isVermilion: false,
            context: context
        )

        let insightW = ReaderBlockMetrics.contrastInsightProseWidth(columnWidth: columnWidth)
        let insightBucket = ReaderProseRasterCache.quantizedWidthBucket(for: insightW)
        insightHeight = ReaderProseRasterCache.shared.measuredHeight(for: contrast.insightSurface, widthBucket: insightBucket)
        insightView.configure(
            surface: contrast.insightSurface,
            widthBucket: insightBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        pillView.setStyle(
            text: "范式对照",
            font: pillView.label.font,
            textColor: colors.secondaryInk,
            fillColor: colors.linen,
            borderColor: colors.hairline
        )
        if let contrast = currentContrast {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: contrast.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        imperativePane.applyThemeColors(colors, isHighContrast: isHighContrast)
        haskellPane.applyThemeColors(colors, isHighContrast: isHighContrast)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.backgroundColor = colors.structuralRule.cgColor
        insightRail.backgroundColor = colors.structuralRule.cgColor
        bottomRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentContrast = nil
        imperativePane.prepareForReuse()
        haskellPane.prepareForReuse()
        insightView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let ruleH: CGFloat = currentIsHighContrast ? 1.0 : 0.5
        var y: CGFloat = 4

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.frame = CGRect(x: 0, y: y, width: w, height: ruleH)
        y += ruleH + 18

        pillView.frame = CGRect(x: 0, y: y + 1, width: pillSize.width, height: pillSize.height)
        titleLabel.frame = CGRect(x: pillSize.width + 10, y: y, width: max(100, w - pillSize.width - 10), height: titleHeight)
        y += titleHeight + 18

        if isWideDetail {
            let paneW = floor((w - 14) * 0.5)
            let rightW = w - paneW - 14
            imperativePane.frame = CGRect(x: 0, y: y, width: paneW, height: imperativePaneHeight)
            haskellPane.frame = CGRect(x: paneW + 14, y: y, width: rightW, height: haskellPaneHeight)
            y += max(imperativePaneHeight, haskellPaneHeight) + 18
        } else {
            imperativePane.frame = CGRect(x: 0, y: y, width: w, height: imperativePaneHeight)
            y += imperativePaneHeight + 12
            haskellPane.frame = CGRect(x: 0, y: y, width: w, height: haskellPaneHeight)
            y += haskellPaneHeight + 18
        }

        insightRail.frame = CGRect(x: 0, y: y + 2, width: 2, height: insightHeight)
        insightView.frame = CGRect(x: ReaderBlockMetrics.contrastInsightLeading, y: y + 2, width: max(120, w - ReaderBlockMetrics.contrastInsightLeading), height: insightHeight)
        y += insightHeight + 4 + 18

        bottomRule.frame = CGRect(x: 0, y: y, width: w, height: ruleH)
        CATransaction.commit()
    }
}

// MARK: - 6. ReaderDerivationHeaderCell (.derivationHeader)

final class ReaderDerivationHeaderCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.derivationHeader"

    private let topRule = CALayer()
    private let pillView = ReaderPillLabelView(horizontalPad: 8, verticalPad: 3, isCapsule: true)
    private let titleLabel = UILabel()
    private var currentHeader: PreparedDerivationHeader?
    private var pillSize: CGSize = .zero
    private var titleHeight: CGFloat = 22

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.addSublayer(topRule)
        contentView.addSubview(pillView)
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = [.staticText, .header]
        contentView.addSubview(titleLabel)
    }

    func configure(
        header: PreparedDerivationHeader,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentHeader = header
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let pillFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        pillView.setStyle(
            text: "等式推导",
            font: pillFont,
            textColor: context.colors.secondaryInk,
            fillColor: context.colors.linen,
            borderColor: context.colors.hairline
        )
        pillSize = pillView.intrinsicPillSize()

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: header.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = max(
            pillSize.height,
            ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, columnWidth - pillSize.width - 10))
        )

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        pillView.setStyle(
            text: "等式推导",
            font: pillView.label.font,
            textColor: colors.secondaryInk,
            fillColor: colors.linen,
            borderColor: colors.hairline
        )
        if let header = currentHeader {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: header.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.backgroundColor = colors.structuralRule.cgColor
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let ruleH: CGFloat = currentIsHighContrast ? 1.0 : 0.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.frame = CGRect(x: 0, y: 4, width: w, height: ruleH)
        CATransaction.commit()

        let y = 4 + ruleH + 18
        pillView.frame = CGRect(x: 0, y: y + 1, width: pillSize.width, height: pillSize.height)
        titleLabel.frame = CGRect(x: pillSize.width + 10, y: y, width: max(100, w - pillSize.width - 10), height: titleHeight)
    }
}

// MARK: - 7. ReaderDerivationStepCell (.derivationStep)

final class ReaderDerivationStepCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.derivationStep"

    private let indexLabel = UILabel()
    private let timelineLine = CALayer()
    private let expressionCard = UIView()
    private let expressionRail = CALayer()
    private let expressionCodeView = MonographCodeSurfaceUIView(frame: .zero)
    private let noteView = MonographProseSurfaceUIView(frame: .zero)
    private let bottomRule = CALayer()

    private var isLastStep: Bool = false
    private var expressionHeight: CGFloat = 44
    private var noteHeight: CGFloat = 24

    override init(frame: CGRect) {
        super.init(frame: frame)
        indexLabel.textAlignment = .center
        indexLabel.numberOfLines = 1
        indexLabel.isAccessibilityElement = false
        contentView.addSubview(indexLabel)
        contentView.layer.addSublayer(timelineLine)

        expressionCard.clipsToBounds = true
        expressionCard.layer.cornerRadius = StudioRadius.sm
        expressionCard.layer.cornerCurve = .continuous
        expressionCard.shouldGroupAccessibilityChildren = false
        contentView.addSubview(expressionCard)

        expressionRail.cornerRadius = 1.25
        expressionRail.cornerCurve = .continuous
        expressionCard.layer.addSublayer(expressionRail)
        expressionCard.addSubview(expressionCodeView)

        contentView.addSubview(noteView)
        contentView.layer.addSublayer(bottomRule)
    }

    func configure(
        step: PreparedDerivationStepRow,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        isLastStep = step.isLast
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        indexLabel.text = step.indexLabel
        indexLabel.font = ReaderUIKitTypography.codeFont(baseSize: 12, weight: .semibold, scale: context.env.fontScale)
        expressionHeight = step.expressionSurface.totalHeight

        expressionCodeView.configure(
            surface: step.expressionSurface,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        let noteW = ReaderBlockMetrics.derivationNoteProseWidth(columnWidth: columnWidth)
        let noteBucket = ReaderProseRasterCache.quantizedWidthBucket(for: noteW)
        noteHeight = ReaderProseRasterCache.shared.measuredHeight(for: step.noteSurface, widthBucket: noteBucket)
        noteView.configure(
            surface: step.noteSurface,
            widthBucket: noteBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        timelineLine.isHidden = step.isLast
        bottomRule.isHidden = !step.isLast

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        indexLabel.textColor = isLastStep ? colors.jade : colors.secondaryInk
        expressionCard.backgroundColor = colors.codeWell
        expressionCard.layer.borderWidth = isHighContrast ? 1.0 : 0.5
        expressionCard.layer.borderColor = colors.hairline.cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        timelineLine.backgroundColor = colors.hairline.cgColor
        expressionRail.backgroundColor = (isLastStep ? colors.jade : colors.structuralRule).cgColor
        bottomRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        expressionCodeView.prepareForReuse()
        noteView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let h = contentView.bounds.height
        let idxH = ceil(indexLabel.font.lineHeight)
        indexLabel.frame = CGRect(x: 0, y: 10, width: ReaderBlockMetrics.derivationIndexWidth, height: idxH)

        let rightX = ReaderBlockMetrics.derivationIndexWidth + ReaderBlockMetrics.derivationColumnGap
        let rightW = max(120, w - rightX)
        expressionCard.frame = CGRect(x: rightX, y: 0, width: rightW, height: expressionHeight)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        expressionRail.frame = CGRect(x: 6, y: 7, width: 2.5, height: max(4, expressionHeight - 14))
        if !isLastStep {
            let lineTop = indexLabel.frame.maxY + 4
            timelineLine.frame = CGRect(
                x: floor((ReaderBlockMetrics.derivationIndexWidth - 1) * 0.5),
                y: lineTop,
                width: 1,
                height: max(0, h - lineTop - 4)
            )
        }
        if isLastStep {
            let ruleH: CGFloat = currentIsHighContrast ? 1.0 : 0.5
            bottomRule.frame = CGRect(x: 0, y: max(0, h - 4 - ruleH), width: w, height: ruleH)
        }
        CATransaction.commit()

        expressionCodeView.frame = CGRect(x: 8.5, y: 0, width: max(20, rightW - 8.5), height: expressionHeight)
        noteView.frame = CGRect(
            x: rightX + ReaderBlockMetrics.derivationNoteLeading,
            y: expressionHeight + 7,
            width: max(120, rightW - ReaderBlockMetrics.derivationNoteLeading),
            height: noteHeight
        )
    }
}

// MARK: - 8. ReaderPitfallCell (.pitfall)

private final class ReaderPitfallCodeStripView: UIView {
    private let iconView = UIImageView()
    private let label = UILabel()
    private let codeView = MonographCodeSurfaceUIView(frame: .zero)
    private var isWrong: Bool = true
    private var headerHeight: CGFloat = 16
    private var codeHeight: CGFloat = 40

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = StudioRadius.sm
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        shouldGroupAccessibilityChildren = false

        iconView.contentMode = .scaleAspectFit
        iconView.isAccessibilityElement = false
        addSubview(iconView)

        label.numberOfLines = 1
        addSubview(label)
        addSubview(codeView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        title: String,
        surface: PreparedCodeSurface,
        isWrong: Bool,
        context: ReaderCellRenderContext
    ) {
        self.isWrong = isWrong
        headerHeight = ReaderBlockMetrics.pitfallStripHeaderHeight(fontScale: context.env.fontScale)
        codeHeight = surface.totalHeight

        let symCfg = UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        iconView.image = UIImage(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill", withConfiguration: symCfg)
        label.text = title
        label.font = ReaderUIKitTypography.codeFont(baseSize: 12, weight: .semibold, scale: context.env.fontScale)

        codeView.configure(
            surface: surface,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )
        applyThemeColors(context.colors)
        setNeedsLayout()
    }

    func applyThemeColors(_ colors: EditorialRasterColors) {
        let tone = isWrong ? colors.pitfallAccent : colors.jade
        backgroundColor = colors.codeWell
        layer.borderColor = colors.hairline.cgColor
        iconView.tintColor = tone
        label.textColor = tone
    }

    func prepareForReuse() {
        codeView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        iconView.frame = CGRect(x: 14, y: 14 + (headerHeight - 13) * 0.5, width: 13, height: 13)
        label.frame = CGRect(x: 32, y: 14, width: max(20, w - 46), height: headerHeight)
        codeView.frame = CGRect(x: 14, y: 14 + headerHeight + 8, width: max(20, w - 28), height: codeHeight)
    }
}

final class ReaderPitfallCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.pitfall"

    private let cardView = UIView()
    private let vermilionRail = CALayer()
    private let badgeIcon = UIImageView()
    private let badgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let bodyProseView = MonographProseSurfaceUIView(frame: .zero)
    private let wrongStrip = ReaderPitfallCodeStripView(frame: .zero)
    private let rightStrip = ReaderPitfallCodeStripView(frame: .zero)

    private var currentPitfall: PreparedPitfall?
    private var isWideDetail: Bool = true
    private var badgeWidth: CGFloat = 52
    private var titleHeight: CGFloat = 22
    private var bodyHeight: CGFloat = 44
    private var wrongHeight: CGFloat = 0
    private var rightHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        cardView.clipsToBounds = true
        cardView.layer.cornerRadius = StudioRadius.md
        cardView.layer.cornerCurve = .continuous
        cardView.shouldGroupAccessibilityChildren = false
        contentView.addSubview(cardView)

        vermilionRail.cornerRadius = 1.5
        vermilionRail.cornerCurve = .continuous
        cardView.layer.addSublayer(vermilionRail)

        let symCfg = UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        badgeIcon.image = UIImage(systemName: "exclamationmark.triangle.fill", withConfiguration: symCfg)
        badgeIcon.contentMode = .scaleAspectFit
        badgeIcon.isAccessibilityElement = false
        cardView.addSubview(badgeIcon)

        badgeLabel.text = "易错点"
        badgeLabel.numberOfLines = 1
        cardView.addSubview(badgeLabel)

        titleLabel.numberOfLines = 0
        cardView.addSubview(titleLabel)
        cardView.addSubview(bodyProseView)
        cardView.addSubview(wrongStrip)
        cardView.addSubview(rightStrip)
    }

    func configure(
        pitfall: PreparedPitfall,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentPitfall = pitfall
        isWideDetail = context.env.isWideDetail
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let innerW = ReaderBlockMetrics.pitfallProseWidth(columnWidth: columnWidth)
        let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        badgeLabel.font = badgeFont
        badgeWidth = ceil(14 + 4 + ReaderUIKitTypography.measureSingleLineWidth("易错点", font: badgeFont))

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: pitfall.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = max(
            ceil(badgeFont.lineHeight),
            ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: max(100, innerW - badgeWidth - 8))
        )

        let bodyBucket = ReaderProseRasterCache.quantizedWidthBucket(for: innerW)
        bodyHeight = ReaderProseRasterCache.shared.measuredHeight(for: pitfall.bodySurface, widthBucket: bodyBucket)
        bodyProseView.configure(
            surface: pitfall.bodySurface,
            widthBucket: bodyBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        if let wrong = pitfall.wrongSurface {
            wrongStrip.isHidden = false
            wrongHeight = ReaderBlockMetrics.pitfallStripHeight(surface: wrong, fontScale: context.env.fontScale)
            wrongStrip.configure(title: "常见误写", surface: wrong, isWrong: true, context: context)
        } else {
            wrongStrip.isHidden = true
            wrongHeight = 0
            wrongStrip.prepareForReuse()
        }

        if let right = pitfall.rightSurface {
            rightStrip.isHidden = false
            rightHeight = ReaderBlockMetrics.pitfallStripHeight(surface: right, fontScale: context.env.fontScale)
            rightStrip.configure(title: "地道写法", surface: right, isWrong: false, context: context)
        } else {
            rightStrip.isHidden = true
            rightHeight = 0
            rightStrip.prepareForReuse()
        }

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        cardView.backgroundColor = colors.pitfallBackground
        cardView.layer.borderWidth = isHighContrast ? 1.25 : 0.5
        cardView.layer.borderColor = colors.pitfallAccent.withAlphaComponent(isHighContrast ? 0.50 : 0.22).cgColor
        badgeIcon.tintColor = colors.pitfallAccent
        badgeLabel.textColor = colors.pitfallAccent
        if let pitfall = currentPitfall {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: pitfall.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        wrongStrip.applyThemeColors(colors)
        rightStrip.applyThemeColors(colors)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        vermilionRail.backgroundColor = colors.pitfallAccent.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentPitfall = nil
        bodyProseView.prepareForReuse()
        wrongStrip.prepareForReuse()
        rightStrip.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = contentView.bounds
        cardView.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        vermilionRail.frame = CGRect(
            x: ReaderBlockMetrics.pitfallRailLeading,
            y: 12,
            width: ReaderBlockMetrics.pitfallRailWidth,
            height: max(8, bounds.height - 24)
        )
        CATransaction.commit()

        let innerX = ReaderBlockMetrics.pitfallRailLeading + ReaderBlockMetrics.pitfallRailWidth + ReaderBlockMetrics.pitfallContentLeading
        let innerW = max(120, bounds.width - innerX - ReaderBlockMetrics.pitfallContentTrailing)
        var y = ReaderBlockMetrics.pitfallContentVertical

        let badgeH = ceil(badgeLabel.font.lineHeight)
        badgeIcon.frame = CGRect(x: innerX, y: y + 3, width: 12, height: 12)
        badgeLabel.frame = CGRect(x: innerX + 16, y: y + 2, width: max(24, badgeWidth - 16), height: badgeH)
        titleLabel.frame = CGRect(x: innerX + badgeWidth + 8, y: y, width: max(100, innerW - badgeWidth - 8), height: titleHeight)
        y += titleHeight + 14

        bodyProseView.frame = CGRect(x: innerX, y: y, width: innerW, height: bodyHeight)
        y += bodyHeight

        let hasWrong = !wrongStrip.isHidden
        let hasRight = !rightStrip.isHidden
        if hasWrong && hasRight {
            y += 14
            if isWideDetail {
                let halfW = floor((innerW - 12) * 0.5)
                wrongStrip.frame = CGRect(x: innerX, y: y, width: halfW, height: wrongHeight)
                rightStrip.frame = CGRect(x: innerX + halfW + 12, y: y, width: innerW - halfW - 12, height: rightHeight)
            } else {
                wrongStrip.frame = CGRect(x: innerX, y: y, width: innerW, height: wrongHeight)
                y += wrongHeight + 10
                rightStrip.frame = CGRect(x: innerX, y: y, width: innerW, height: rightHeight)
            }
        } else if hasWrong {
            y += 14
            wrongStrip.frame = CGRect(x: innerX, y: y, width: innerW, height: wrongHeight)
        } else if hasRight {
            y += 14
            rightStrip.frame = CGRect(x: innerX, y: y, width: innerW, height: rightHeight)
        }
    }
}

// MARK: - 9. ReaderKeyPointsCell (.keyPoints — Pooled Native Rows + Instant Archival Highlight Toggle!)

private final class ReaderKeyPointRowView: UIView {
    private let highlightRail = CALayer()
    private let indexLabel = UILabel()
    private let proseView = MonographProseSurfaceUIView(frame: .zero)
    private let highlightedTextLabel = UILabel()
    private let toggleButton = ReaderQuietUIButton(type: .custom)
    private let toggleBadgeBg = CALayer()

    private(set) var itemId: String = ""
    private var currentItem: PreparedKeyPointItem?
    private var isItemHighlighted: Bool = false
    private var proseHeight: CGFloat = 24
    private var currentFontScale: ReaderFontScale = .standard
    private var onToggle: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = StudioRadius.sm
        layer.cornerCurve = .continuous
        shouldGroupAccessibilityChildren = false

        highlightRail.cornerRadius = 1.25
        highlightRail.cornerCurve = .continuous
        layer.addSublayer(highlightRail)

        indexLabel.numberOfLines = 1
        indexLabel.isAccessibilityElement = false
        addSubview(indexLabel)

        addSubview(proseView)

        highlightedTextLabel.numberOfLines = 0
        highlightedTextLabel.isHidden = true
        addSubview(highlightedTextLabel)

        toggleBadgeBg.cornerRadius = StudioRadius.xs
        toggleBadgeBg.cornerCurve = .continuous
        toggleButton.layer.insertSublayer(toggleBadgeBg, at: 0)
        toggleButton.pressedAlpha = 0.78
        toggleButton.addTarget(self, action: #selector(handleToggleTap), for: .touchUpInside)
        addSubview(toggleButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        item: PreparedKeyPointItem,
        proseWidthBucket: Int,
        proseHeight: CGFloat,
        isHighlighted: Bool,
        context: ReaderCellRenderContext,
        onToggle: @escaping (String) -> Void
    ) {
        self.itemId = item.id
        self.currentItem = item
        self.isItemHighlighted = isHighlighted
        self.proseHeight = proseHeight
        self.currentFontScale = context.env.fontScale
        self.onToggle = onToggle

        indexLabel.text = item.indexLabel
        indexLabel.font = ReaderUIKitTypography.codeFont(baseSize: 11.5, weight: .semibold, scale: context.env.fontScale)

        proseView.configure(
            surface: item.surface,
            widthBucket: proseWidthBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        applyHighlightVisuals(
            isHighlighted: isHighlighted,
            colors: context.colors,
            animated: false
        )
        setNeedsLayout()
    }

    func setHighlighted(
        _ highlighted: Bool,
        colors: EditorialRasterColors,
        animated: Bool
    ) {
        guard isItemHighlighted != highlighted else { return }
        isItemHighlighted = highlighted
        applyHighlightVisuals(isHighlighted: highlighted, colors: colors, animated: animated)
    }

    func applyThemeColors(_ colors: EditorialRasterColors) {
        applyHighlightVisuals(isHighlighted: isItemHighlighted, colors: colors, animated: false)
    }

    private func applyHighlightVisuals(
        isHighlighted: Bool,
        colors: EditorialRasterColors,
        animated: Bool
    ) {
        let apply = {
            self.backgroundColor = isHighlighted ? colors.archivalWash : .clear
            self.layer.borderWidth = isHighlighted ? 0.6 : 0
            self.layer.borderColor = isHighlighted ? colors.archivalBorder.cgColor : UIColor.clear.cgColor

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.highlightRail.isHidden = !isHighlighted
            self.highlightRail.backgroundColor = colors.archivalRail.cgColor
            self.toggleBadgeBg.isHidden = !isHighlighted
            self.toggleBadgeBg.backgroundColor = colors.archivalWash.cgColor
            CATransaction.commit()

            self.indexLabel.textColor = isHighlighted ? colors.archivalIcon : colors.accent
            self.proseView.isHidden = isHighlighted
            self.highlightedTextLabel.isHidden = !isHighlighted

            if isHighlighted, let item = self.currentItem {
                let bodyFont = ReaderUIKitTypography.font(baseSize: 16, weight: .regular, scale: self.currentFontScale)
                let codeFont = ReaderUIKitTypography.codeFont(baseSize: 14, weight: .medium, scale: self.currentFontScale)
                self.highlightedTextLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                    from: item.text,
                    baseFont: bodyFont,
                    baseColor: colors.ink,
                    inlineCodeFont: codeFont,
                    inlineCodeColor: colors.inlineCodeInk,
                    lineSpacing: 7 * self.currentFontScale.scaleMultiplier
                )
            }

            let symCfg = UIImage.SymbolConfiguration(
                pointSize: 13,
                weight: isHighlighted ? .semibold : .regular
            )
            let symName = isHighlighted ? "checkmark.circle.fill" : "highlighter"
            self.toggleButton.setImage(UIImage(systemName: symName, withConfiguration: symCfg), for: .normal)
            self.toggleButton.tintColor = isHighlighted ? colors.archivalIcon : colors.mutedInk
            if let item = self.currentItem {
                self.toggleButton.accessibilityLabel = isHighlighted
                    ? "取消高亮要点 \(item.indexLabel)"
                    : "高亮要点 \(item.indexLabel)"
                self.toggleButton.accessibilityTraits = isHighlighted ? [.button, .selected] : [.button]
            }
        }

        if animated {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: apply)
        } else {
            apply()
        }
    }

    func prepareForReuse() {
        itemId = ""
        currentItem = nil
        onToggle = nil
        proseView.prepareForReuse()
        highlightedTextLabel.attributedText = nil
    }

    @objc private func handleToggleTap() {
        guard !itemId.isEmpty else { return }
        ReaderInteractiveTapGate.markHandled()
        StudioHaptics.tap()
        onToggle?(itemId)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        let hPad = ReaderBlockMetrics.keyPointsRowHorizontalPad
        let vPad = ReaderBlockMetrics.keyPointsRowVerticalPad

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightRail.frame = CGRect(x: hPad, y: vPad + 2, width: 2.5, height: max(8, h - (vPad + 2) * 2))
        CATransaction.commit()

        let idxX = hPad + ReaderBlockMetrics.keyPointsRowRailSlot
        let idxH = ceil(indexLabel.font.lineHeight)
        indexLabel.frame = CGRect(x: idxX, y: vPad + 3, width: ReaderBlockMetrics.keyPointsIndexWidth, height: idxH)

        let btnW = ReaderBlockMetrics.keyPointsButtonWidth
        let btnX = w - hPad - btnW
        let btnY = floor((h - 44) * 0.5)
        toggleButton.frame = CGRect(x: btnX, y: max(0, btnY), width: btnW, height: 44)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        toggleBadgeBg.frame = CGRect(x: (btnW - 30) * 0.5, y: 7, width: 30, height: 30)
        CATransaction.commit()

        let textX = idxX + ReaderBlockMetrics.keyPointsIndexWidth + ReaderBlockMetrics.keyPointsIndexGap
        let textW = max(120, btnX - ReaderBlockMetrics.keyPointsButtonGap - textX)
        // Use exact `proseHeight` (rather than stretching to the 44pt minimum tap-target row height)
        // so single-line key points align cleanly at the top with `indexLabel` in both rasterized
        // (`proseView`) and highlighted (`UILabel`) modes.
        let textFrame = CGRect(x: textX, y: vPad, width: textW, height: max(1, proseHeight))
        proseView.frame = textFrame
        highlightedTextLabel.frame = textFrame
    }
}

final class ReaderKeyPointsCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.keyPoints"

    private let cardView = UIView()
    private let cardRail = CALayer()
    private let headerIcon = UIImageView()
    private let headerTitle = UILabel()
    private let highlightPill = UIView()
    private let highlightPillIcon = UIImageView()
    private let highlightPillLabel = UILabel()

    private var rowViews: [ReaderKeyPointRowView] = []
    private var currentPoints: PreparedKeyPoints?
    private var currentMetrics: ReaderKeyPointsMetrics?
    private var currentHighlightCount: Int = 0
    private var onToggleHighlight: ((String) -> Bool)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        cardView.clipsToBounds = true
        cardView.layer.cornerRadius = StudioRadius.md
        cardView.layer.cornerCurve = .continuous
        cardView.shouldGroupAccessibilityChildren = false
        contentView.addSubview(cardView)

        cardRail.cornerRadius = 1.25
        cardRail.cornerCurve = .continuous
        cardView.layer.addSublayer(cardRail)

        let symCfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .regular)
        headerIcon.image = UIImage(systemName: "bookmark.fill", withConfiguration: symCfg)
        headerIcon.contentMode = .scaleAspectFit
        headerIcon.isAccessibilityElement = false
        cardView.addSubview(headerIcon)

        headerTitle.text = "核心要点"
        headerTitle.numberOfLines = 1
        cardView.addSubview(headerTitle)

        highlightPill.layer.cornerCurve = .continuous
        highlightPill.isHidden = true
        cardView.addSubview(highlightPill)

        let pillSymCfg = UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        highlightPillIcon.image = UIImage(systemName: "highlighter", withConfiguration: pillSymCfg)
        highlightPillIcon.contentMode = .scaleAspectFit
        highlightPillIcon.isAccessibilityElement = false
        highlightPill.addSubview(highlightPillIcon)

        highlightPillLabel.numberOfLines = 1
        highlightPill.addSubview(highlightPillLabel)
    }

    func configure(
        points: PreparedKeyPoints,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext,
        isHighlighted: (String) -> Bool,
        onToggleHighlight: @escaping (String) -> Bool
    ) {
        currentPoints = points
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale
        self.onToggleHighlight = onToggleHighlight

        let metrics = ReaderBlockMetrics.keyPointsMetrics(
            points: points,
            columnWidth: columnWidth,
            fontScale: context.env.fontScale
        )
        currentMetrics = metrics

        headerTitle.font = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, scale: context.env.fontScale)
        highlightPillLabel.font = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .semibold, scale: context.env.fontScale)

        // Ensure pooled row views count matches points.items.count
        while rowViews.count < points.items.count {
            let rv = ReaderKeyPointRowView(frame: .zero)
            cardView.addSubview(rv)
            rowViews.append(rv)
        }

        var activeCount = 0
        for (idx, item) in points.items.enumerated() {
            let rv = rowViews[idx]
            rv.isHidden = false
            let highlighted = isHighlighted(item.id)
            if highlighted { activeCount += 1 }
            rv.configure(
                item: item,
                proseWidthBucket: metrics.proseWidthBucket,
                proseHeight: metrics.proseHeights[idx],
                isHighlighted: highlighted,
                context: context,
                onToggle: { [weak self] tappedId in
                    self?.handleRowToggle(tappedId)
                }
            )
        }
        if rowViews.count > points.items.count {
            for idx in points.items.count..<rowViews.count {
                rowViews[idx].isHidden = true
                rowViews[idx].prepareForReuse()
            }
        }

        currentHighlightCount = activeCount
        updateHighlightPill(count: activeCount, colors: context.colors, animated: false)
        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    /// Synchronizes external highlight changes (e.g. from Folio Pill bookmarks/highlights sheet)
    /// without re-configuring prose bitmaps!
    func syncHighlights(isHighlighted: (String) -> Bool) {
        guard let points = currentPoints else { return }
        let colors = EditorialRasterColors.resolve(isDark: currentIsDark, isHighContrast: currentIsHighContrast)
        var activeCount = 0
        for (idx, item) in points.items.enumerated() where idx < rowViews.count {
            let highlighted = isHighlighted(item.id)
            if highlighted { activeCount += 1 }
            rowViews[idx].setHighlighted(highlighted, colors: colors, animated: false)
        }
        if activeCount != currentHighlightCount {
            currentHighlightCount = activeCount
            updateHighlightPill(count: activeCount, colors: colors, animated: false)
            setNeedsLayout()
        }
    }

    private func handleRowToggle(_ itemId: String) {
        guard let nowHighlighted = onToggleHighlight?(itemId),
              let points = currentPoints else { return }
        let colors = EditorialRasterColors.resolve(isDark: currentIsDark, isHighContrast: currentIsHighContrast)
        if let idx = points.items.firstIndex(where: { $0.id == itemId }), idx < rowViews.count {
            rowViews[idx].setHighlighted(nowHighlighted, colors: colors, animated: true)
            currentHighlightCount = max(0, currentHighlightCount + (nowHighlighted ? 1 : -1))
            updateHighlightPill(count: currentHighlightCount, colors: colors, animated: true)
            setNeedsLayout()
        }
    }

    private func updateHighlightPill(count: Int, colors: EditorialRasterColors, animated: Bool) {
        let apply = {
            self.highlightPill.isHidden = (count <= 0)
            if count > 0 {
                self.highlightPillLabel.text = "已高亮 \(count) 条"
                self.highlightPill.backgroundColor = colors.archivalWash
                self.highlightPillIcon.tintColor = colors.archivalIcon
                self.highlightPillLabel.textColor = colors.archivalIcon
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.cardRail.backgroundColor = (count > 0 ? colors.archivalRail : colors.structuralRule).cgColor
            CATransaction.commit()
        }
        if animated {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: apply)
        } else {
            apply()
        }
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        cardView.backgroundColor = colors.folio
        cardView.layer.borderWidth = isHighContrast ? 1.25 : 0.5
        cardView.layer.borderColor = colors.hairline.cgColor
        headerIcon.tintColor = colors.secondaryInk
        headerTitle.textColor = colors.ink
        updateHighlightPill(count: currentHighlightCount, colors: colors, animated: false)
        for rv in rowViews where !rv.isHidden {
            rv.applyThemeColors(colors)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentPoints = nil
        currentMetrics = nil
        onToggleHighlight = nil
        for rv in rowViews {
            rv.isHidden = true
            rv.prepareForReuse()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let metrics = currentMetrics, let points = currentPoints else { return }
        let bounds = contentView.bounds
        cardView.frame = bounds

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cardRail.frame = CGRect(
            x: ReaderBlockMetrics.keyPointsRailLeading,
            y: 10,
            width: ReaderBlockMetrics.keyPointsRailWidth,
            height: max(8, bounds.height - 20)
        )
        CATransaction.commit()

        let contentX = ReaderBlockMetrics.keyPointsRailLeading + ReaderBlockMetrics.keyPointsRailWidth + ReaderBlockMetrics.keyPointsContentLeading
        let contentW = max(160, bounds.width - contentX - ReaderBlockMetrics.keyPointsContentTrailing)
        var y = ReaderBlockMetrics.keyPointsContentVertical

        let titleH = ceil(headerTitle.font.lineHeight)
        let headerMidY = y + metrics.headerHeight * 0.5
        headerIcon.frame = CGRect(x: contentX, y: floor(headerMidY - 6), width: 12, height: 12)
        headerTitle.frame = CGRect(x: contentX + 18, y: floor(headerMidY - titleH * 0.5), width: 120, height: titleH)

        if !highlightPill.isHidden {
            let textW = ReaderUIKitTypography.measureSingleLineWidth(highlightPillLabel.text ?? "", font: highlightPillLabel.font)
            let pillH = ceil(highlightPillLabel.font.lineHeight + 6)
            let pillW = ceil(8 + 10 + 4 + textW + 8)
            highlightPill.frame = CGRect(
                x: contentX + contentW - pillW,
                y: floor(headerMidY - pillH * 0.5),
                width: pillW,
                height: pillH
            )
            highlightPill.layer.cornerRadius = pillH * 0.5
            highlightPillIcon.frame = CGRect(x: 8, y: floor((pillH - 10) * 0.5), width: 10, height: 10)
            highlightPillLabel.frame = CGRect(x: 22, y: 3, width: ceil(textW + 2), height: ceil(highlightPillLabel.font.lineHeight))
        }

        y += metrics.headerHeight + ReaderBlockMetrics.keyPointsHeaderSpacing

        for idx in 0..<points.items.count where idx < rowViews.count {
            let rowH = metrics.rowHeights[idx]
            rowViews[idx].frame = CGRect(x: contentX, y: y, width: contentW, height: rowH)
            y += rowH + ReaderBlockMetrics.keyPointsRowSpacing
        }
    }
}

// MARK: - 10. ReaderDivisionHeaderCell (.monographDivision)

final class ReaderDivisionHeaderCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.divisionHeader"

    private let topRule = CALayer()
    private let badgeView = ReaderPillLabelView(horizontalPad: 7, verticalPad: 3, isCapsule: false)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    private var badgeSize: CGSize = .zero
    private var titleHeight: CGFloat = 28
    private var subtitleHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.addSublayer(topRule)
        badgeView.accessibilityElementsHidden = true
        contentView.addSubview(badgeView)

        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = [.staticText, .header]
        contentView.addSubview(titleLabel)

        subtitleLabel.numberOfLines = 0
        contentView.addSubview(subtitleLabel)
    }

    func configure(
        indexLabel: String,
        title: String,
        subtitle: String?,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let badgeFont = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, design: .serif, scale: context.env.fontScale)
        badgeView.setStyle(
            text: indexLabel,
            font: badgeFont,
            textColor: context.colors.ink,
            fillColor: context.colors.linen,
            borderColor: context.colors.hairline,
            borderWidth: 0.5,
            cornerRadius: StudioRadius.xs
        )
        badgeSize = badgeView.intrinsicPillSize()

        let headFont = ReaderUIKitTypography.headingFont(scale: context.env.fontScale)
        titleLabel.font = headFont
        titleLabel.text = title
        titleHeight = max(
            badgeSize.height,
            ReaderUIKitTypography.measurePlainHeight(title, font: headFont, maxWidth: max(100, columnWidth - badgeSize.width - 12))
        )

        if let subtitle, !subtitle.isEmpty {
            subtitleLabel.isHidden = false
            let capFont = ReaderUIKitTypography.captionFont(scale: context.env.fontScale)
            let pStyle = NSMutableParagraphStyle()
            pStyle.lineSpacing = 4 * context.env.fontScale.scaleMultiplier
            subtitleLabel.attributedText = NSAttributedString(
                string: subtitle,
                attributes: [.font: capFont, .paragraphStyle: pStyle]
            )
            subtitleHeight = ReaderUIKitTypography.measurePlainHeight(
                subtitle,
                font: capFont,
                maxWidth: columnWidth,
                lineSpacing: 4 * context.env.fontScale.scaleMultiplier
            )
        } else {
            subtitleLabel.isHidden = true
            subtitleHeight = 0
        }

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        badgeView.setStyle(
            text: badgeView.label.text ?? "",
            font: badgeView.label.font,
            textColor: colors.ink,
            fillColor: colors.linen,
            borderColor: colors.hairline,
            borderWidth: 0.5,
            cornerRadius: StudioRadius.xs
        )
        titleLabel.textColor = colors.ink
        subtitleLabel.textColor = colors.secondaryInk
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.backgroundColor = colors.structuralRule.cgColor
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let ruleH: CGFloat = currentIsHighContrast ? 1.0 : 0.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topRule.frame = CGRect(x: 0, y: 0, width: w, height: ruleH)
        CATransaction.commit()

        var y = ruleH + 10
        badgeView.frame = CGRect(x: 0, y: y + 2, width: badgeSize.width, height: badgeSize.height)
        titleLabel.frame = CGRect(x: badgeSize.width + 12, y: y, width: max(100, w - badgeSize.width - 12), height: titleHeight)
        y += titleHeight

        if !subtitleLabel.isHidden {
            y += 10
            subtitleLabel.frame = CGRect(x: 0, y: y, width: w, height: subtitleHeight)
        }
    }
}

// MARK: - 11. ReaderMinorSubheadingCell (.minorSubheading)

final class ReaderMinorSubheadingCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.minorSubheading"

    private let titleLabel = UILabel()
    private let trailingRule = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = [.staticText, .header]
        contentView.addSubview(titleLabel)
        contentView.layer.addSublayer(trailingRule)
    }

    func configure(title: String, context: ReaderCellRenderContext) {
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        titleLabel.font = ReaderUIKitTypography.subheadFont(scale: context.env.fontScale)
        titleLabel.text = title
        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        titleLabel.textColor = colors.ink
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trailingRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let h = contentView.bounds.height
        let textW = min(w - 24, ReaderUIKitTypography.measureSingleLineWidth(titleLabel.text ?? "", font: titleLabel.font) + 2)
        titleLabel.frame = CGRect(x: 0, y: 0, width: max(60, textW), height: h)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let ruleX = titleLabel.frame.maxX + 10
        trailingRule.frame = CGRect(x: ruleX, y: floor(h * 0.5), width: max(0, w - ruleX), height: 0.5)
        CATransaction.commit()
    }
}

// MARK: - 12. ReaderGhcExtensionCell (.ghcExtension)

final class ReaderGhcExtensionCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.ghcExtension"

    private let nameLabel = UILabel()
    private let statusLabel = UILabel()
    private let pragmaContainer = UIView()
    private let pragmaLabel = UILabel()
    private let summaryView = MonographProseSurfaceUIView(frame: .zero)
    private let plateView = ReaderCodePlateContainerView(frame: .zero)
    private let bottomRule = CALayer()

    private var isDefaultExt: Bool = false
    private var headerHeight: CGFloat = 22
    private var statusWidth: CGFloat = 90
    private var pragmaHeight: CGFloat = 26
    private var pragmaWidth: CGFloat = 180
    private var summaryHeight: CGFloat = 40
    private var plateHeight: CGFloat = 80

    override init(frame: CGRect) {
        super.init(frame: frame)
        nameLabel.numberOfLines = 0
        contentView.addSubview(nameLabel)

        statusLabel.numberOfLines = 1
        statusLabel.textAlignment = .right
        contentView.addSubview(statusLabel)

        pragmaContainer.layer.cornerRadius = StudioRadius.xs
        pragmaContainer.layer.cornerCurve = .continuous
        pragmaContainer.layer.borderWidth = 0.5
        contentView.addSubview(pragmaContainer)

        pragmaLabel.numberOfLines = 0
        pragmaContainer.addSubview(pragmaLabel)

        contentView.addSubview(summaryView)
        contentView.addSubview(plateView)
        contentView.layer.addSublayer(bottomRule)
    }

    func configure(
        ext: PreparedGhcExtension,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        isDefaultExt = ext.isDefault
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let statusFont = ReaderUIKitTypography.codeFont(baseSize: 12, scale: context.env.fontScale)
        let statusText = "\(ext.status) · GHC \(ext.since)"

        nameLabel.font = titleFont
        nameLabel.text = ext.name
        statusLabel.font = statusFont
        statusLabel.text = statusText
        statusWidth = ReaderUIKitTypography.measureSingleLineWidth(statusText, font: statusFont)
        headerHeight = max(
            ceil(statusFont.lineHeight),
            ReaderUIKitTypography.measurePlainHeight(ext.name, font: titleFont, maxWidth: max(100, columnWidth - statusWidth - 12))
        )

        let pragmaFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, scale: context.env.fontScale)
        pragmaLabel.font = pragmaFont
        pragmaLabel.text = ext.pragma
        let singlePragmaW = ReaderUIKitTypography.measureSingleLineWidth(ext.pragma, font: pragmaFont) + 20
        pragmaWidth = min(columnWidth, singlePragmaW)
        pragmaHeight = ReaderUIKitTypography.measurePlainHeight(ext.pragma, font: pragmaFont, maxWidth: max(100, columnWidth - 20)) + 10

        let summaryBucket = ReaderProseRasterCache.quantizedWidthBucket(for: columnWidth)
        summaryHeight = ReaderProseRasterCache.shared.measuredHeight(for: ext.summarySurface, widthBucket: summaryBucket)
        summaryView.configure(
            surface: ext.summarySurface,
            widthBucket: summaryBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        plateHeight = ReaderBlockMetrics.codePlateMetrics(
            plate: ext.example,
            columnWidth: columnWidth,
            fontScale: context.env.fontScale,
            allowsTypeQueryBadge: false
        ).totalHeight
        plateView.configure(plate: ext.example, columnWidth: columnWidth, context: context, onLookupTypeQuery: nil)

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        nameLabel.textColor = colors.ink
        statusLabel.textColor = isDefaultExt ? colors.jade : colors.mutedInk
        pragmaContainer.backgroundColor = colors.codeWell
        pragmaContainer.layer.borderColor = colors.hairline.cgColor
        pragmaLabel.textColor = colors.codeInk
        plateView.applyThemeColors(colors, isDark: isDark, isHighContrast: isHighContrast)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        summaryView.prepareForReuse()
        plateView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        var y: CGFloat = 0

        nameLabel.frame = CGRect(x: 0, y: y, width: max(100, w - statusWidth - 12), height: headerHeight)
        statusLabel.frame = CGRect(x: w - statusWidth, y: y + 2, width: statusWidth, height: ceil(statusLabel.font.lineHeight))
        y += headerHeight + 12

        pragmaContainer.frame = CGRect(x: 0, y: y, width: pragmaWidth, height: pragmaHeight)
        pragmaLabel.frame = pragmaContainer.bounds.insetBy(dx: 10, dy: 5)
        y += pragmaHeight + 12

        summaryView.frame = CGRect(x: 0, y: y, width: w, height: summaryHeight)
        y += summaryHeight + 12

        plateView.frame = CGRect(x: 0, y: y, width: w, height: plateHeight)
        y += plateHeight + 16

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.frame = CGRect(x: 0, y: y, width: w, height: 0.5)
        CATransaction.commit()
    }
}

// MARK: - 13. ReaderDeepInsightCell (.deepInsight)

final class ReaderDeepInsightCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.deepInsight"

    private let tagPill = ReaderPillLabelView(horizontalPad: 8, verticalPad: 3, isCapsule: true)
    private let sourceLabel = UILabel()
    private let titleLabel = UILabel()
    private let bodyView = MonographProseSurfaceUIView(frame: .zero)
    private let plateView = ReaderCodePlateContainerView(frame: .zero)
    private let bottomRule = CALayer()

    private var currentInsight: PreparedDeepInsight?
    private var tagSize: CGSize = .zero
    private var metaHeight: CGFloat = 20
    private var titleHeight: CGFloat = 22
    private var bodyHeight: CGFloat = 44
    private var plateHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(tagPill)
        sourceLabel.numberOfLines = 1
        contentView.addSubview(sourceLabel)
        titleLabel.numberOfLines = 0
        contentView.addSubview(titleLabel)
        contentView.addSubview(bodyView)
        contentView.addSubview(plateView)
        contentView.layer.addSublayer(bottomRule)
    }

    func configure(
        insight: PreparedDeepInsight,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentInsight = insight
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        tagPill.setStyle(
            text: insight.tag,
            font: badgeFont,
            textColor: context.colors.secondaryInk,
            fillColor: context.colors.linen,
            borderColor: context.colors.hairline
        )
        tagSize = tagPill.intrinsicPillSize()

        let fnFont = ReaderUIKitTypography.footnoteFont(scale: context.env.fontScale)
        sourceLabel.font = fnFont
        sourceLabel.text = insight.source
        metaHeight = max(tagSize.height, ceil(fnFont.lineHeight))

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: insight.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: columnWidth)

        let bodyBucket = ReaderProseRasterCache.quantizedWidthBucket(for: columnWidth)
        bodyHeight = ReaderProseRasterCache.shared.measuredHeight(for: insight.bodySurface, widthBucket: bodyBucket)
        bodyView.configure(
            surface: insight.bodySurface,
            widthBucket: bodyBucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        if let code = insight.code {
            plateView.isHidden = false
            plateHeight = ReaderBlockMetrics.codePlateMetrics(
                plate: code,
                columnWidth: columnWidth,
                fontScale: context.env.fontScale,
                allowsTypeQueryBadge: false
            ).totalHeight
            plateView.configure(plate: code, columnWidth: columnWidth, context: context, onLookupTypeQuery: nil)
        } else {
            plateView.isHidden = true
            plateHeight = 0
            plateView.prepareForReuse()
        }

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        tagPill.setStyle(
            text: tagPill.label.text ?? "",
            font: tagPill.label.font,
            textColor: colors.secondaryInk,
            fillColor: colors.linen,
            borderColor: colors.hairline
        )
        sourceLabel.textColor = colors.mutedInk
        if let insight = currentInsight {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: insight.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        if !plateView.isHidden {
            plateView.applyThemeColors(colors, isDark: isDark, isHighContrast: isHighContrast)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentInsight = nil
        bodyView.prepareForReuse()
        plateView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        var y: CGFloat = 0

        tagPill.frame = CGRect(x: 0, y: floor((metaHeight - tagSize.height) * 0.5), width: tagSize.width, height: tagSize.height)
        let srcH = ceil(sourceLabel.font.lineHeight)
        sourceLabel.frame = CGRect(x: tagSize.width + 8, y: floor((metaHeight - srcH) * 0.5), width: max(40, w - tagSize.width - 8), height: srcH)
        y += metaHeight + 12

        titleLabel.frame = CGRect(x: 0, y: y, width: w, height: titleHeight)
        y += titleHeight + 12

        bodyView.frame = CGRect(x: 0, y: y, width: w, height: bodyHeight)
        y += bodyHeight

        if !plateView.isHidden {
            y += 14
            plateView.frame = CGRect(x: 0, y: y, width: w, height: plateHeight)
            y += plateHeight
        }

        y += 18
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.frame = CGRect(x: 0, y: y, width: w, height: 0.5)
        CATransaction.commit()
    }
}

// MARK: - 14. ReaderPitfallSummaryCell (.pitfallSummaryItem)

final class ReaderPitfallSummaryCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.pitfallSummary"

    private let indexLabel = UILabel()
    private let titleLabel = UILabel()
    private let detailView = MonographProseSurfaceUIView(frame: .zero)
    private let bottomRule = CALayer()

    private var currentItem: PreparedPitfallSummaryItem?
    private var titleHeight: CGFloat = 22
    private var detailHeight: CGFloat = 36

    override init(frame: CGRect) {
        super.init(frame: frame)
        indexLabel.numberOfLines = 1
        indexLabel.isAccessibilityElement = false
        contentView.addSubview(indexLabel)
        titleLabel.numberOfLines = 0
        contentView.addSubview(titleLabel)
        contentView.addSubview(detailView)
        contentView.layer.addSublayer(bottomRule)
    }

    func configure(
        item: PreparedPitfallSummaryItem,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext
    ) {
        currentItem = item
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        indexLabel.font = ReaderUIKitTypography.codeFont(baseSize: 12, weight: .semibold, scale: context.env.fontScale)
        indexLabel.text = item.indexLabel

        let rightW = ReaderBlockMetrics.pitfallSummaryProseWidth(columnWidth: columnWidth)
        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: item.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: rightW)

        let bucket = ReaderProseRasterCache.quantizedWidthBucket(for: rightW)
        detailHeight = ReaderProseRasterCache.shared.measuredHeight(for: item.detailSurface, widthBucket: bucket)
        detailView.configure(
            surface: item.detailSurface,
            widthBucket: bucket,
            isDark: context.isDark,
            isHighContrast: context.isHighContrast,
            scale: context.scale
        )

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        indexLabel.textColor = colors.pitfallAccent
        if let item = currentItem {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: item.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.backgroundColor = colors.hairline.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentItem = nil
        detailView.prepareForReuse()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let h = contentView.bounds.height
        let idxH = ceil(indexLabel.font.lineHeight)
        indexLabel.frame = CGRect(x: 0, y: 12, width: ReaderBlockMetrics.pitfallSummaryIndexWidth, height: idxH)

        let rightX = ReaderBlockMetrics.pitfallSummaryIndexWidth + ReaderBlockMetrics.pitfallSummaryGap
        let rightW = max(120, w - rightX)
        titleLabel.frame = CGRect(x: rightX, y: 10, width: rightW, height: titleHeight)
        detailView.frame = CGRect(x: rightX, y: 10 + titleHeight + 5, width: rightW, height: detailHeight)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomRule.frame = CGRect(x: 0, y: max(0, h - 0.5), width: w, height: 0.5)
        CATransaction.commit()
    }
}

// MARK: - 15. ReaderReductionBridgeCell (.reductionHandoff — Pure UIKit Card + Native CTA Button)

final class ReaderReductionBridgeCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.reductionBridge"

    private let cardView = UIView()
    private let accentRail = CALayer()
    private let badgeIcon = UIImageView()
    private let badgeLabel = UILabel()
    private let stepsLabel = UILabel()
    private let titleLabel = UILabel()
    private let taglineLabel = UILabel()
    private let exprBox = UIView()
    private let exprCodeView = MonographCodeSurfaceUIView(frame: .zero)
    private let ctaButton = ReaderQuietUIButton(type: .custom)

    private var currentHandoff: PreparedReductionHandoff?
    private var onJumpToReduction: ((String) -> Void)?
    private var topRowHeight: CGFloat = 16
    private var titleHeight: CGFloat = 22
    private var taglineHeight: CGFloat = 0
    private var exprHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        cardView.clipsToBounds = true
        cardView.layer.cornerRadius = StudioRadius.md
        cardView.layer.cornerCurve = .continuous
        cardView.shouldGroupAccessibilityChildren = false
        contentView.addSubview(cardView)

        accentRail.cornerRadius = 1.25
        accentRail.cornerCurve = .continuous
        cardView.layer.addSublayer(accentRail)

        let symCfg = UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        badgeIcon.image = UIImage(systemName: "arrow.triangle.branch", withConfiguration: symCfg)
        badgeIcon.contentMode = .scaleAspectFit
        badgeIcon.isAccessibilityElement = false
        cardView.addSubview(badgeIcon)

        badgeLabel.text = "归约推演"
        badgeLabel.numberOfLines = 1
        cardView.addSubview(badgeLabel)

        stepsLabel.numberOfLines = 1
        stepsLabel.textAlignment = .right
        cardView.addSubview(stepsLabel)

        titleLabel.numberOfLines = 0
        cardView.addSubview(titleLabel)

        taglineLabel.numberOfLines = 0
        cardView.addSubview(taglineLabel)

        exprBox.layer.cornerRadius = StudioRadius.sm
        exprBox.layer.cornerCurve = .continuous
        exprBox.layer.borderWidth = 0.5
        exprBox.clipsToBounds = true
        exprBox.shouldGroupAccessibilityChildren = false
        cardView.addSubview(exprBox)
        exprBox.addSubview(exprCodeView)

        ctaButton.pressedAlpha = 0.76
        ctaButton.addTarget(self, action: #selector(handleCTATap), for: .touchUpInside)
        cardView.addSubview(ctaButton)
    }

    func configure(
        handoff: PreparedReductionHandoff,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext,
        onJumpToReduction: @escaping (String) -> Void
    ) {
        currentHandoff = handoff
        self.onJumpToReduction = onJumpToReduction
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let innerW = max(120, columnWidth - (ReaderBlockMetrics.bridgeRailLeading + ReaderBlockMetrics.bridgeRailWidth + ReaderBlockMetrics.bridgeContentLeading + ReaderBlockMetrics.bridgeContentTrailing))
        let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        badgeLabel.font = badgeFont
        topRowHeight = max(16, ceil(badgeFont.lineHeight))

        if handoff.totalSteps > 0 {
            stepsLabel.isHidden = false
            stepsLabel.font = ReaderUIKitTypography.codeFont(baseSize: 12, scale: context.env.fontScale)
            stepsLabel.text = "\(handoff.totalSteps) 步展开"
        } else {
            stepsLabel.isHidden = true
        }

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        let titleAttr = ReaderUIKitTypography.nsAttributedString(
            from: handoff.title,
            baseFont: titleFont,
            baseColor: context.colors.ink,
            inlineCodeColor: context.colors.inlineCodeInk
        )
        titleLabel.attributedText = titleAttr
        titleHeight = ReaderUIKitTypography.measureTextHeight(titleAttr, maxWidth: innerW)

        if let tagline = handoff.tagline {
            taglineLabel.isHidden = false
            let capFont = ReaderUIKitTypography.captionFont(scale: context.env.fontScale)
            let tagAttr = ReaderUIKitTypography.nsAttributedString(
                from: tagline,
                baseFont: capFont,
                baseColor: context.colors.secondaryInk,
                inlineCodeColor: context.colors.inlineCodeInk,
                lineSpacing: 5 * context.env.fontScale.scaleMultiplier
            )
            taglineLabel.attributedText = tagAttr
            taglineHeight = ReaderUIKitTypography.measureTextHeight(tagAttr, maxWidth: innerW)
        } else {
            taglineLabel.isHidden = true
            taglineHeight = 0
        }

        if let exprSurf = handoff.expressionSurface {
            exprBox.isHidden = false
            exprHeight = exprSurf.totalHeight + 22
            exprCodeView.configure(
                surface: exprSurf,
                isDark: context.isDark,
                isHighContrast: context.isHighContrast,
                scale: context.scale
            )
        } else {
            exprBox.isHidden = true
            exprHeight = 0
            exprCodeView.prepareForReuse()
        }

        configureCTAButton(context: context, rawTitle: handoff.rawTitle)
        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    private func configureCTAButton(context: ReaderCellRenderContext, rawTitle: String) {
        var cfg = UIButton.Configuration.filled()
        cfg.cornerStyle = .capsule
        cfg.baseBackgroundColor = context.colors.accent
        cfg.baseForegroundColor = context.accentForeground
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14)
        cfg.imagePadding = 6
        let symCfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        cfg.image = UIImage(systemName: "arrow.up.right", withConfiguration: symCfg)
        cfg.imagePlacement = .trailing
        let btnFont = ReaderUIKitTypography.font(baseSize: 12.5, weight: .semibold, scale: context.env.fontScale)
        var titleAttr = AttributedString("步进推演")
        titleAttr.font = Font(btnFont)
        cfg.attributedTitle = titleAttr
        ctaButton.configuration = cfg
        ctaButton.accessibilityLabel = "在归约步进实验台推演 \(rawTitle)"
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        cardView.backgroundColor = colors.folio
        cardView.layer.borderWidth = isHighContrast ? 1.25 : 0.5
        cardView.layer.borderColor = colors.hairline.cgColor
        badgeIcon.tintColor = colors.accent
        badgeLabel.textColor = colors.accent
        stepsLabel.textColor = colors.mutedInk
        exprBox.backgroundColor = colors.codeWell
        exprBox.layer.borderColor = colors.hairline.cgColor

        if let handoff = currentHandoff {
            let titleFont = ReaderUIKitTypography.cardTitleFont(scale: currentFontScale)
            titleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: handoff.title,
                baseFont: titleFont,
                baseColor: colors.ink,
                inlineCodeColor: colors.inlineCodeInk
            )
            if let tagline = handoff.tagline {
                let capFont = ReaderUIKitTypography.captionFont(scale: currentFontScale)
                taglineLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                    from: tagline,
                    baseFont: capFont,
                    baseColor: colors.secondaryInk,
                    inlineCodeColor: colors.inlineCodeInk,
                    lineSpacing: 5 * currentFontScale.scaleMultiplier
                )
            }
            if var cfg = ctaButton.configuration {
                cfg.baseBackgroundColor = colors.accent
                cfg.baseForegroundColor = isDark ? colors.canvas : .white
                ctaButton.configuration = cfg
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRail.backgroundColor = colors.accent.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentHandoff = nil
        onJumpToReduction = nil
        exprCodeView.prepareForReuse()
    }

    @objc private func handleCTATap() {
        guard let id = currentHandoff?.scenarioId else { return }
        ReaderInteractiveTapGate.markHandled()
        StudioHaptics.tap()
        onJumpToReduction?(id)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = contentView.bounds
        cardView.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRail.frame = CGRect(
            x: ReaderBlockMetrics.bridgeRailLeading,
            y: 12,
            width: ReaderBlockMetrics.bridgeRailWidth,
            height: max(8, bounds.height - 24)
        )
        CATransaction.commit()

        let innerX = ReaderBlockMetrics.bridgeRailLeading + ReaderBlockMetrics.bridgeRailWidth + ReaderBlockMetrics.bridgeContentLeading
        let innerW = max(120, bounds.width - innerX - ReaderBlockMetrics.bridgeContentTrailing)
        var y: CGFloat = 18

        badgeIcon.frame = CGRect(x: innerX, y: y + (topRowHeight - 12) * 0.5, width: 12, height: 12)
        badgeLabel.frame = CGRect(x: innerX + 17, y: y, width: 110, height: topRowHeight)
        if !stepsLabel.isHidden {
            stepsLabel.frame = CGRect(x: innerX + innerW - 110, y: y, width: 110, height: topRowHeight)
        }
        y += topRowHeight + 14

        titleLabel.frame = CGRect(x: innerX, y: y, width: innerW, height: titleHeight)
        y += titleHeight
        if !taglineLabel.isHidden {
            y += 6
            taglineLabel.frame = CGRect(x: innerX, y: y, width: innerW, height: taglineHeight)
            y += taglineHeight
        }
        if !exprBox.isHidden {
            y += 14
            exprBox.frame = CGRect(x: innerX, y: y, width: innerW, height: exprHeight)
            exprCodeView.frame = exprBox.bounds.insetBy(dx: 14, dy: 11)
            y += exprHeight
        }

        y += 14
        let fitted = ctaButton.sizeThatFits(CGSize(width: innerW, height: 44))
        let btnW = min(innerW, max(108, ceil(fitted.width)))
        let btnH: CGFloat = 38
        ctaButton.frame = CGRect(x: innerX + innerW - btnW, y: y + 3, width: btnW, height: btnH)
    }
}

// MARK: - 16. ReaderPlaygroundBridgeCell (.playgroundBridge — Pure UIKit Card + Native CTA Button)

final class ReaderPlaygroundBridgeCell: ReaderBaseMonographCell {
    static let reuseId = "monograph.playgroundBridge"

    private let cardButton = ReaderQuietUIButton(type: .custom)
    private let accentRail = CALayer()
    private let badgeIcon = UIImageView()
    private let badgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let descLabel = UILabel()
    private let sampleBox = UIView()
    private let sampleLabel = UILabel()
    private let ctaPill = UIView()
    private let ctaLabel = UILabel()
    private let ctaArrow = UIImageView()

    private var currentBridge: PreparedPlaygroundBridge?
    private var onJumpToPlayground: ((InteractivePlaygroundKind) -> Void)?
    private var isSideBySide: Bool = true
    private var topRowHeight: CGFloat = 16
    private var titleHeight: CGFloat = 22
    private var descHeight: CGFloat = 20
    private var samplePlateHeight: CGFloat = 36
    private var ctaWidth: CGFloat = 110

    override init(frame: CGRect) {
        super.init(frame: frame)
        cardButton.pressedAlpha = 0.88
        cardButton.clipsToBounds = true
        cardButton.layer.cornerRadius = StudioRadius.md
        cardButton.layer.cornerCurve = .continuous
        cardButton.addTarget(self, action: #selector(handleCardTap), for: .touchUpInside)
        contentView.addSubview(cardButton)

        accentRail.cornerRadius = 1.25
        accentRail.cornerCurve = .continuous
        cardButton.layer.addSublayer(accentRail)

        badgeIcon.contentMode = .scaleAspectFit
        badgeIcon.isUserInteractionEnabled = false
        cardButton.addSubview(badgeIcon)

        badgeLabel.numberOfLines = 1
        badgeLabel.isUserInteractionEnabled = false
        cardButton.addSubview(badgeLabel)

        titleLabel.numberOfLines = 0
        titleLabel.isUserInteractionEnabled = false
        cardButton.addSubview(titleLabel)

        descLabel.numberOfLines = 0
        descLabel.isUserInteractionEnabled = false
        cardButton.addSubview(descLabel)

        sampleBox.layer.cornerRadius = StudioRadius.sm
        sampleBox.layer.cornerCurve = .continuous
        sampleBox.layer.borderWidth = 0.5
        sampleBox.isUserInteractionEnabled = false
        cardButton.addSubview(sampleBox)

        sampleLabel.isUserInteractionEnabled = false
        sampleBox.addSubview(sampleLabel)

        ctaPill.layer.cornerCurve = .continuous
        ctaPill.isUserInteractionEnabled = false
        cardButton.addSubview(ctaPill)

        ctaLabel.numberOfLines = 1
        ctaLabel.isUserInteractionEnabled = false
        ctaPill.addSubview(ctaLabel)

        let arrowCfg = UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        ctaArrow.image = UIImage(systemName: "arrow.up.right", withConfiguration: arrowCfg)
        ctaArrow.contentMode = .scaleAspectFit
        ctaArrow.alpha = 0.90
        ctaArrow.isUserInteractionEnabled = false
        ctaPill.addSubview(ctaArrow)
    }

    func configure(
        bridge: PreparedPlaygroundBridge,
        columnWidth: CGFloat,
        context: ReaderCellRenderContext,
        onJumpToPlayground: @escaping (InteractivePlaygroundKind) -> Void
    ) {
        currentBridge = bridge
        self.onJumpToPlayground = onJumpToPlayground
        currentIsDark = context.isDark
        currentIsHighContrast = context.isHighContrast
        currentScale = context.scale
        currentFontScale = context.env.fontScale

        let innerW = max(120, columnWidth - (ReaderBlockMetrics.bridgeRailLeading + ReaderBlockMetrics.bridgeRailWidth + ReaderBlockMetrics.bridgeContentLeading + ReaderBlockMetrics.bridgeContentTrailing))
        let symCfg = UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        badgeIcon.image = UIImage(systemName: bridge.iconName, withConfiguration: symCfg)

        let badgeFont = ReaderUIKitTypography.codeFont(baseSize: 11, weight: .medium, scale: context.env.fontScale)
        badgeLabel.font = badgeFont
        badgeLabel.text = bridge.badgeText
        topRowHeight = max(16, ceil(badgeFont.lineHeight))

        let titleFont = ReaderUIKitTypography.cardTitleFont(scale: context.env.fontScale)
        titleLabel.font = titleFont
        titleLabel.text = bridge.title
        titleHeight = ReaderUIKitTypography.measurePlainHeight(bridge.title, font: titleFont, maxWidth: innerW)

        let capFont = ReaderUIKitTypography.captionFont(scale: context.env.fontScale)
        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = 4.5 * context.env.fontScale.scaleMultiplier
        descLabel.attributedText = NSAttributedString(
            string: bridge.description,
            attributes: [.font: capFont, .paragraphStyle: pStyle]
        )
        descHeight = ReaderUIKitTypography.measurePlainHeight(
            bridge.description,
            font: capFont,
            maxWidth: innerW,
            lineSpacing: 4.5 * context.env.fontScale.scaleMultiplier
        )

        isSideBySide = context.env.isWideDetail && context.env.fontScale != .large
        let sampleFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, scale: context.env.fontScale)
        let sampleAttr = ReaderUIKitTypography.nsAttributedString(
            from: bridge.highlightedSample,
            baseFont: sampleFont,
            baseColor: context.colors.codeInk,
            lineSpacing: isSideBySide ? 0 : 3,
            preserveSyntaxColors: true
        )
        sampleLabel.numberOfLines = isSideBySide ? 1 : 0
        sampleLabel.lineBreakMode = isSideBySide ? .byTruncatingTail : .byWordWrapping
        sampleLabel.attributedText = sampleAttr

        if isSideBySide {
            samplePlateHeight = ceil(sampleFont.lineHeight) + 18
        } else {
            samplePlateHeight = ReaderUIKitTypography.measureTextHeight(sampleAttr, maxWidth: max(100, innerW - 24)) + 18
        }

        let ctaFont = ReaderUIKitTypography.font(baseSize: 13, weight: .semibold, scale: context.env.fontScale)
        ctaLabel.font = ctaFont
        ctaLabel.text = bridge.ctaLabel
        let ctaTextW = ReaderUIKitTypography.measureSingleLineWidth(bridge.ctaLabel, font: ctaFont)
        ctaWidth = ceil(16 + ctaTextW + 6 + 13 + 16)

        cardButton.accessibilityLabel = "\(bridge.title)。\(bridge.description)。\(bridge.ctaLabel)"

        applyThemeColors(context.colors, isDark: context.isDark, isHighContrast: context.isHighContrast)
        setNeedsLayout()
    }

    override func applyThemeColors(_ colors: EditorialRasterColors, isDark: Bool, isHighContrast: Bool) {
        cardButton.backgroundColor = colors.folio
        cardButton.layer.borderWidth = isHighContrast ? 1.25 : 0.5
        cardButton.layer.borderColor = colors.hairline.cgColor
        badgeIcon.tintColor = colors.accent
        badgeLabel.textColor = colors.accent
        titleLabel.textColor = colors.ink
        descLabel.textColor = colors.secondaryInk
        sampleBox.backgroundColor = colors.codeWell
        sampleBox.layer.borderColor = colors.hairline.cgColor
        ctaPill.backgroundColor = colors.accent
        let accentFg: UIColor = isDark ? colors.canvas : .white
        ctaLabel.textColor = accentFg
        ctaArrow.tintColor = accentFg

        if let bridge = currentBridge {
            let sampleFont = ReaderUIKitTypography.codeFont(baseSize: 12.5, scale: currentFontScale)
            sampleLabel.attributedText = ReaderUIKitTypography.nsAttributedString(
                from: bridge.highlightedSample,
                baseFont: sampleFont,
                baseColor: colors.codeInk,
                lineSpacing: isSideBySide ? 0 : 3,
                preserveSyntaxColors: true
            )
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRail.backgroundColor = colors.accent.cgColor
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentBridge = nil
        onJumpToPlayground = nil
    }

    @objc private func handleCardTap() {
        guard let kind = currentBridge?.kind else { return }
        ReaderInteractiveTapGate.markHandled()
        StudioHaptics.tap()
        onJumpToPlayground?(kind)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = contentView.bounds
        cardButton.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accentRail.frame = CGRect(
            x: ReaderBlockMetrics.bridgeRailLeading,
            y: 12,
            width: ReaderBlockMetrics.bridgeRailWidth,
            height: max(8, bounds.height - 24)
        )
        CATransaction.commit()

        let innerX = ReaderBlockMetrics.bridgeRailLeading + ReaderBlockMetrics.bridgeRailWidth + ReaderBlockMetrics.bridgeContentLeading
        let innerW = max(120, bounds.width - innerX - ReaderBlockMetrics.bridgeContentTrailing)
        var y: CGFloat = 16

        badgeIcon.frame = CGRect(x: innerX, y: y + (topRowHeight - 12) * 0.5, width: 12, height: 12)
        badgeLabel.frame = CGRect(x: innerX + 17, y: y, width: max(60, innerW - 17), height: topRowHeight)
        y += topRowHeight + 12

        titleLabel.frame = CGRect(x: innerX, y: y, width: innerW, height: titleHeight)
        y += titleHeight + 5

        descLabel.frame = CGRect(x: innerX, y: y, width: innerW, height: descHeight)
        y += descHeight + 12

        let ctaH: CGFloat = 40
        if isSideBySide {
            let rowH = max(samplePlateHeight, ctaH)
            let sampleW = max(80, innerW - ctaWidth - 12)
            sampleBox.frame = CGRect(x: innerX, y: y + floor((rowH - samplePlateHeight) * 0.5), width: sampleW, height: samplePlateHeight)
            sampleLabel.frame = sampleBox.bounds.insetBy(dx: 12, dy: 9)

            ctaPill.frame = CGRect(x: innerX + innerW - ctaWidth, y: y + floor((rowH - ctaH) * 0.5), width: ctaWidth, height: ctaH)
        } else {
            sampleBox.frame = CGRect(x: innerX, y: y, width: innerW, height: samplePlateHeight)
            sampleLabel.frame = sampleBox.bounds.insetBy(dx: 12, dy: 9)
            y += samplePlateHeight + 10
            ctaPill.frame = CGRect(x: innerX + innerW - ctaWidth, y: y, width: ctaWidth, height: ctaH)
        }

        ctaPill.layer.cornerRadius = ctaH * 0.5
        let ctaTextH = ceil(ctaLabel.font.lineHeight)
        let ctaTextW = max(20, ctaWidth - 16 - 6 - 13 - 16)
        ctaLabel.frame = CGRect(x: 16, y: floor((ctaH - ctaTextH) * 0.5), width: ctaTextW, height: ctaTextH)
        ctaArrow.frame = CGRect(x: ctaWidth - 16 - 12, y: floor((ctaH - 12) * 0.5), width: 12, height: 12)
    }
}
