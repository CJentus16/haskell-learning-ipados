import SwiftUI
import UIKit

// MARK: - Editorial Badge (Calm Monochrome Neutral by Default, Functional Semantics Only on Request)

public enum EditorialBadgeTone: Sendable {
    case neutral
    case accent
    case warn
    case fault
    case verified
}

public struct EditorialBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let text: String
    public var tone: EditorialBadgeTone
    public var systemImage: String?

    public init(_ text: String, tone: EditorialBadgeTone = .neutral, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2)
            }
            Text(text)
                .font(EditorialFonts.monoBadge)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(backgroundColor)
        )
        .overlay(
            Capsule()
                .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral: return palette.secondaryInk
        case .accent: return palette.accent
        case .warn: return palette.warn
        case .fault: return palette.fault
        case .verified: return palette.verified
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .neutral: return palette.folio
        case .accent: return palette.accentTint
        case .warn: return palette.warnTint
        case .fault: return palette.faultTint
        case .verified: return palette.verifiedTint
        }
    }

    private var borderColor: Color {
        if palette.isHighContrast {
            return foregroundColor.opacity(0.55)
        }
        switch tone {
        case .neutral: return palette.hairline
        case .accent: return palette.accent.opacity(0.22)
        case .warn: return palette.warn.opacity(0.24)
        case .fault: return palette.fault.opacity(0.24)
        case .verified: return palette.verified.opacity(0.24)
        }
    }
}

// MARK: - Delicate 0.5pt Apple Hairline Divider

public struct HairlineDivider: View {
    @Environment(\.editorialPalette) private var palette

    public var structural: Bool
    public var color: Color?

    public init(structural: Bool = false, color: Color? = nil) {
        self.structural = structural
        self.color = color
    }

    public var body: some View {
        Rectangle()
            .fill(color ?? (structural ? palette.structuralRule : palette.hairline))
            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Editorial Section Header

public struct EditorialSectionHeader<Accessory: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let eyebrow: String?
    public let title: String
    public let subtitle: String?
    private let accessory: Accessory

    public init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.scaledCode(
                                11,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ))
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaledHeading(fontScale),
                        color: palette.ink,
                        codePointSize: 18,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                Spacer(minLength: 8)

                accessory
            }

            if let subtitle, !subtitle.isEmpty {
                EditorialInlineText(
                    subtitle,
                    font: EditorialFonts.scaledCaption(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )
            }

            HairlineDivider()
                .padding(.top, 4)
        }
    }
}

public extension EditorialSectionHeader where Accessory == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) {
            EmptyView()
        }
    }
}

// MARK: - Code Plate View (Sculpted Architectural Code Well — Zero Copy-Button Clutter)

public struct CodePlateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String?
    public let code: String
    public let displayCode: String?
    public let description: String?
    public let expectedOutput: String?
    public let typeQuery: String?
    public let languageLabel: String
    public let codeFont: Font?
    public let showLineNumbers: Bool
    public let railColor: Color?
    public let onLookupTypeQuery: ((String) -> Void)?

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell",
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil,
        onLookupTypeQuery: ((String) -> Void)? = nil
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
        self.codeFont = codeFont
        self.showLineNumbers = showLineNumbers
        self.railColor = railColor
        self.onLookupTypeQuery = onLookupTypeQuery
    }

    public init(
        snippet: CodeSnippet,
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil,
        onLookupTypeQuery: ((String) -> Void)? = nil
    ) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell",
            codeFont: codeFont,
            showLineNumbers: showLineNumbers,
            railColor: railColor,
            onLookupTypeQuery: onLookupTypeQuery
        )
    }

    private var normalizedTypeQuery: String? {
        guard let raw = typeQuery?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private var visibleCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    private var lineCount: Int {
        var count = 1
        for scalar in visibleCode.unicodeScalars where scalar == "\n" {
            count += 1
        }
        return count
    }

    private var lineNumberText: String {
        (1...lineCount).map(String.init).joined(separator: "\n")
    }

    public var body: some View {
        let resolvedFont = codeFont ?? EditorialFonts.scaledCodeBody(fontScale)
        let resolvedLineSpacing = 4.5 * fontScale.codeScaleMultiplier
        let resolvedRail = railColor ?? palette.subtleCodeRail
        let shouldShowGutter = showLineNumbers && lineCount >= 2
        let isDefaultHaskell = languageLabel.lowercased().contains("haskell")
        let highlighted = isDefaultHaskell
            ? HaskellSyntaxHighlighter.highlight(visibleCode)
            : AttributedString(visibleCode)
        let hasHeaderTitle = title != nil && !(title?.isEmpty ?? true)
        let lookupQuery = (onLookupTypeQuery != nil) ? normalizedTypeQuery : nil

        HStack(alignment: .top, spacing: 0) {
            // Sculptural architectural left accent rail
            Rectangle()
                .fill(resolvedRail)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                if hasHeaderTitle || lookupQuery != nil || !isDefaultHaskell {
                    codeHeaderBar(
                        hasHeaderTitle: hasHeaderTitle,
                        lookupQuery: lookupQuery,
                        isDefaultHaskell: isDefaultHaskell
                    )
                    HairlineDivider()
                }

                codeSurfaceRow(
                    highlighted: highlighted,
                    resolvedFont: resolvedFont,
                    resolvedLineSpacing: resolvedLineSpacing,
                    shouldShowGutter: shouldShowGutter
                )

                if hasFooterContent {
                    HairlineDivider()
                    codeFooterSection
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.adaptiveCardTopBorder, palette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
    }

    private var hasFooterContent: Bool {
        (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true))
            || (description != nil && !(description?.isEmpty ?? true))
    }

    // Quiet architectural title bar (shown when a title, typeQuery lookup pill, or non-default language label adds meaning)
    private func codeHeaderBar(
        hasHeaderTitle: Bool,
        lookupQuery: String?,
        isDefaultHaskell: Bool
    ) -> some View {
        HStack(spacing: 8) {
            if let title, !title.isEmpty {
                EditorialInlineText(
                    title,
                    font: EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                        scale: fontScale
                    ),
                    color: palette.secondaryInk,
                    codePointSize: 12,
                    lineSpacing: 1,
                    lineLimit: 1,
                    showCodeBackground: false
                )
            } else if !languageLabel.isEmpty {
                Text(languageLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeMuted)
            }

            Spacer(minLength: 8)

            if let query = lookupQuery, let onLookupTypeQuery {
                typeQueryLookupPill(query: query, onLookupTypeQuery: onLookupTypeQuery)
            }

            if !languageLabel.isEmpty, hasHeaderTitle, !isDefaultHaskell {
                Text(languageLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeMuted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(palette.codeHeader)
    }

    private func typeQueryLookupPill(
        query: String,
        onLookupTypeQuery: @escaping (String) -> Void
    ) -> some View {
        Button {
            StudioHaptics.selection()
            onLookupTypeQuery(query)
        } label: {
            HStack(spacing: 4) {
                Text("λ")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                Text(query)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(palette.accentTint, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        palette.accent.opacity(palette.isHighContrast ? 0.55 : 0.24),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(maxWidth: 210, alignment: .trailing)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("在 Hackage 查询 \(query) 的类型签名")
        .accessibilityHint("轻点跳转到 Hackage 类型检索")
    }

    // Code surface with optional fixed monospace line-number margin (keeps .textSelection pure)
    private func codeSurfaceRow(
        highlighted: AttributedString,
        resolvedFont: Font,
        resolvedLineSpacing: CGFloat,
        shouldShowGutter: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if shouldShowGutter {
                Text(lineNumberText)
                    .font(resolvedFont.monospacedDigit())
                    .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                    .lineSpacing(resolvedLineSpacing)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, 14)
                    .padding(.trailing, 10)
                    .padding(.vertical, 15)
                    .frame(maxHeight: .infinity, alignment: .topTrailing)
                    .background(palette.codeGutterBackground)
                    .accessibilityHidden(true)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5)
                    .accessibilityHidden(true)
            }

            // Horizontally scrollable code well (text remains selectable on long-press)
            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(resolvedFont)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(resolvedLineSpacing)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, shouldShowGutter ? 14 : 18)
                    .padding(.trailing, 18)
                    .padding(.vertical, 15)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // Optional expected output or concise description footer
    private var codeFooterSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let expectedOutput, !expectedOutput.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Text("输出")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .padding(.top, 2)
                    ScrollView(.horizontal) {
                        Text(expectedOutput)
                            .font(EditorialFonts.scaledCodeCaption(fontScale))
                            .foregroundStyle(palette.codeInk.opacity(0.92))
                            .textSelection(.enabled)
                    }
                    .scrollIndicators(.hidden)
                }
            }

            if let description, !description.isEmpty {
                EditorialInlineText(
                    description,
                    font: EditorialFonts.scaledFootnote(fontScale),
                    color: palette.codeMuted,
                    codePointSize: 12.5,
                    lineSpacing: 3
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.codeHeader.opacity(0.38))
    }
}

// MARK: - Pitfall Callout View (Editorial 3pt Vermilion Rail — Zero Copy-Button Clutter)

public struct PitfallCalloutView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let bodyText: String
    public let wrongCode: String?
    public let rightCode: String?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil
    ) {
        self.title = title
        self.bodyText = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
    }

    public init(pitfall: PitfallCallout) {
        self.init(
            title: pitfall.title,
            body: pitfall.body,
            wrongCode: pitfall.wrongCode,
            rightCode: pitfall.rightCode
        )
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.vermilion)
                .frame(width: 2.5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        "易错点 · \(title)",
                        font: EditorialFonts.scaled(
                            16.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                EditorialInlineText(
                    bodyText,
                    font: EditorialFonts.scaledBody(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 14.5,
                    lineSpacing: 5
                )

                if hasContrastCode {
                    contrastCodeSection
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.antiPatternSurface)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var hasContrastCode: Bool {
        let hasWrong = !(wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasRight = !(rightCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasWrong || hasRight
    }

    @ViewBuilder
    private var contrastCodeSection: some View {
        if horizontalSizeClass == .regular,
           let wrongCode, !wrongCode.isEmpty,
           let rightCode, !rightCode.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let wrongCode, !wrongCode.isEmpty {
                    contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                }
                if let rightCode, !rightCode.isEmpty {
                    contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
                }
            }
        }
    }

    private func contrastBlock(label: String, code: String, isWrong: Bool) -> some View {
        let accent = isWrong ? palette.vermilion : palette.jade

        return VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(accent)

            ScrollView(.horizontal) {
                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .scrollIndicators(.hidden)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(accent.opacity(palette.isHighContrast ? 0.55 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }
}

// MARK: - Silky Fluid Disclosure Choreography (Reduce-Motion Safe)

/// Smoothly rotating disclosure chevron calibrated to `EditorialMotion.disclosure`.
public struct EditorialDisclosureChevron: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    public var tint: Color?

    public init(isExpanded: Bool, tint: Color? = nil) {
        self.isExpanded = isExpanded
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: "chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint ?? palette.mutedInk)
            .rotationEffect(.degrees(isExpanded ? 180 : 0))
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: isExpanded
            )
            .accessibilityHidden(true)
    }
}

/// Standalone masked fluid reveal container for custom headers, sidebar outlines, and quiz explanations.
/// Uses `.clipped()` + weighted `EditorialMotion.disclosure` spring for silky height/opacity/offset reveals.
public struct EditorialFluidReveal<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    private let content: () -> Content

    public init(
        isExpanded: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isExpanded = isExpanded
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isExpanded {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .offset(y: -8))
                                    .combined(with: .scale(scale: 0.985, anchor: .top)),
                                removal: .opacity
                                    .combined(with: .offset(y: -6))
                            )
                    )
            }
        }
        .clipped()
        .animation(
            EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

/// Reusable Apple-grade fluid disclosure combining a tactile >=44pt header button, smoothly rotating chevron,
/// built-in `StudioHaptics.selection()`, and masked `.clipped()` spring height/opacity/offset reveal
/// (with optional `instantBodySwap` for heavy video/Lottie drawers like `原理动态演示`).
public struct EditorialFluidDisclosure<Header: View, Content: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding public var isExpanded: Bool
    public var showChevron: Bool
    public var chevronTint: Color?
    public var headerPadding: EdgeInsets
    public var contentSpacing: CGFloat
    public var showDividerWhenExpanded: Bool
    public var instantBodySwap: Bool
    public var accessibilityExpandLabel: String?
    public var accessibilityCollapseLabel: String?

    private let header: (Bool) -> Header
    private let content: () -> Content

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        instantBodySwap: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping (Bool) -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isExpanded = isExpanded
        self.showChevron = showChevron
        self.chevronTint = chevronTint
        self.headerPadding = headerPadding
        self.contentSpacing = contentSpacing
        self.showDividerWhenExpanded = showDividerWhenExpanded
        self.instantBodySwap = instantBodySwap
        self.accessibilityExpandLabel = accessibilityExpandLabel
        self.accessibilityCollapseLabel = accessibilityCollapseLabel
        self.header = header
        self.content = content
    }

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        instantBodySwap: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            isExpanded: isExpanded,
            showChevron: showChevron,
            chevronTint: chevronTint,
            headerPadding: headerPadding,
            contentSpacing: contentSpacing,
            showDividerWhenExpanded: showDividerWhenExpanded,
            instantBodySwap: instantBodySwap,
            accessibilityExpandLabel: accessibilityExpandLabel,
            accessibilityCollapseLabel: accessibilityCollapseLabel,
            header: { _ in header() },
            content: content
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            Button {
                StudioHaptics.selection()
                if reduceMotion || instantBodySwap {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        isExpanded.toggle()
                    }
                } else {
                    withAnimation(EditorialMotion.disclosure) {
                        isExpanded.toggle()
                    }
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    header(isExpanded)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if showChevron {
                        EditorialDisclosureChevron(
                            isExpanded: isExpanded,
                            tint: chevronTint ?? palette.mutedInk
                        )
                    }
                }
                .padding(headerPadding)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .modifier(DisclosureAccessibilityLabelModifier(
                isExpanded: isExpanded,
                expandLabel: accessibilityExpandLabel,
                collapseLabel: accessibilityCollapseLabel
            ))

            if instantBodySwap {
                if isExpanded {
                    VStack(alignment: .leading, spacing: 0) {
                        if showDividerWhenExpanded {
                            HairlineDivider()
                        }
                        content()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transaction { tx in
                        tx.animation = nil
                    }
                }
            } else {
                EditorialFluidReveal(isExpanded: isExpanded) {
                    VStack(alignment: .leading, spacing: 0) {
                        if showDividerWhenExpanded {
                            HairlineDivider()
                        }
                        content()
                    }
                }
            }
        }
        .animation(
            instantBodySwap ? nil : EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

private struct DisclosureAccessibilityLabelModifier: ViewModifier {
    let isExpanded: Bool
    let expandLabel: String?
    let collapseLabel: String?

    func body(content: Content) -> some View {
        if let label = isExpanded ? collapseLabel : expandLabel {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - Responsive Wrapping Flow Layout (Zero Tag Clipping)

public struct EditorialFlowLayout: Layout {
    public struct Cache {
        var lastProposedWidth: CGFloat = -1
        var subviewSizes: [CGSize] = []
    }

    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat = 6, verticalSpacing: CGFloat = 6) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    public func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.lastProposedWidth = -1
        cache.subviewSizes.removeAll(keepingCapacity: true)
    }

    private func resolvedSizes(
        maxWidth: CGFloat,
        subviews: Subviews,
        cache: inout Cache
    ) -> [CGSize] {
        let normalizedWidth = maxWidth.isFinite ? maxWidth : -2
        if cache.subviewSizes.count == subviews.count,
           abs(cache.lastProposedWidth - normalizedWidth) < 0.5 {
            return cache.subviewSizes
        }

        let childProposal = ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil)
        var measured: [CGSize] = []
        measured.reserveCapacity(subviews.count)
        for subview in subviews {
            measured.append(subview.sizeThatFits(childProposal))
        }
        cache.lastProposedWidth = normalizedWidth
        cache.subviewSizes = measured
        return measured
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Cache
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let sizes = resolvedSizes(maxWidth: maxWidth, subviews: subviews, cache: &cache)
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for size in sizes {
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        let totalHeight = subviews.isEmpty ? 0 : (currentY + rowHeight)
        let finalWidth = maxWidth.isFinite ? maxWidth : measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Cache
    ) {
        let maxWidth = bounds.width
        let sizes = resolvedSizes(maxWidth: maxWidth, subviews: subviews, cache: &cache)
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let size = sizes[index]
            if currentX > bounds.minX && currentX + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

/// Isolated Lottie leaf resolving live dark mode when hosted inside an adaptive `EditorialPalette`
/// without forcing parent `ConceptMediaPlayerView` / `ChapterReaderView` rows to re-evaluate on theme switch.
struct AdaptiveConceptLottieLeaf: View {
    @Environment(\.colorScheme) private var colorScheme

    let resourceName: String
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let fallbackIsDark: Bool
    let isAdaptivePalette: Bool
    @Binding var progress: Double

    init(
        resourceName: String,
        loopMode: LottieLoopMode,
        speed: Double,
        isPlaying: Bool,
        fallbackIsDark: Bool,
        isAdaptivePalette: Bool,
        progress: Binding<Double>
    ) {
        self.resourceName = resourceName
        self.loopMode = loopMode
        self.speed = speed
        self.isPlaying = isPlaying
        self.fallbackIsDark = fallbackIsDark
        self.isAdaptivePalette = isAdaptivePalette
        self._progress = progress
    }

    var body: some View {
        LottieAnimationView(
            name: resourceName,
            loopMode: loopMode,
            speed: speed,
            isPlaying: isPlaying,
            isDarkTheme: isAdaptivePalette ? (colorScheme == .dark) : fallbackIsDark,
            progress: $progress
        )
    }
}

// MARK: - Raycast Floating Bottom HUD Toast (Non-Blocking Tactile Pill)

public struct StudioHudToastView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let toast: StudioHudToast

    @State private var didAppear: Bool = false

    public init(toast: StudioHudToast) {
        self.toast = toast
    }

    private var toneColor: Color {
        switch toast.tone {
        case .neutral: return palette.ink
        case .accent: return palette.accent
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        }
    }

    private var iconWash: Color {
        switch toast.tone {
        case .neutral: return palette.linen
        case .accent: return palette.accentTint
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        }
    }

    private var badgeForeground: Color {
        switch toast.tone {
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    private var badgeBackground: Color {
        switch toast.tone {
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }

    public var body: some View {
        let pillContent = HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(iconWash)
                    .frame(width: 24, height: 24)
                Image(systemName: toast.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(toneColor)
                    .symbolEffect(.bounce.up, value: didAppear)
                    .symbolEffectsRemoved(reduceMotion)
            }
            .accessibilityHidden(true)

            Text(toast.message)
                .font(EditorialFonts.captionProse)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            if let badge = toast.badge, !badge.isEmpty {
                Text(badge)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(badgeForeground)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(badgeBackground, in: Capsule())
                    .lineLimit(1)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, toast.badge == nil ? 16 : 11)
        .padding(.vertical, 8)

        Group {
            if #available(iOS 26.0, *) {
                pillContent
                    .background(
                        palette.elevatedSurface.opacity(palette.isDark ? 0.62 : 0.72),
                        in: Capsule()
                    )
                    .glassEffect(.regular, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.42 : 0.14),
                        radius: 16,
                        x: 0,
                        y: 8
                    )
            } else {
                // Opaque sculpted studio capsule on iPadOS 17 with shape-attached shadow
                // (avoids live CABackdropLayer blur and offscreen composite shadow rasterization on A10X).
                pillContent
                    .background(
                        Capsule()
                            .fill(palette.elevatedSurface)
                            .shadow(
                                color: Color.black.opacity(palette.isDark ? 0.30 : 0.10),
                                radius: 6,
                                x: 0,
                                y: 3
                            )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
            }
        }
        .allowsHitTesting(false)
        .transition(
            reduceMotion
                ? .opacity
                : .asymmetric(
                    insertion: .move(edge: .bottom)
                        .combined(with: .opacity)
                        .combined(with: .scale(scale: 0.94)),
                    removal: .opacity
                        .combined(with: .scale(scale: 0.97))
                )
        )
        .onAppear {
            didAppear = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(toast.badge.map { "\(toast.message)，\($0)" } ?? toast.message)
    }
}

// MARK: - Raycast-Inspired Native iPadOS Tactile Haptic Engine

@MainActor
public enum StudioHaptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// Crisp light physical tap (bookmark ribbon, highlight, card flip, control toggle).
    public static func tap() {
        lightImpact.impactOccurred(intensity: 0.72)
    }

    /// Slightly fuller tactile confirmation (chapter jump, mode shift, drawer expansion).
    public static func impact() {
        mediumImpact.impactOccurred(intensity: 0.65)
    }

    /// Subtle detent tick (segmented toggle, filter chip, scrubber tick, step advance).
    public static func selection() {
        selectionGenerator.selectionChanged()
    }

    /// Celebratory tactile feedback (checkpoint solved, prediction correct, Typed Hole unified, card mastered).
    public static func success() {
        notificationGenerator.notificationOccurred(.success)
    }

    /// Gentle non-punitive tactile nudge paired with `EditorialShakeEffect` on an incorrect guess.
    public static func softError() {
        notificationGenerator.notificationOccurred(.warning)
    }
}

// MARK: - Brilliant Gentle Horizontal Shake Effect (Respects Reduce Motion)

public struct EditorialShakeEffect: GeometryEffect {
    public var animatableData: CGFloat
    public var amplitude: CGFloat
    public var shakesPerUnit: CGFloat

    public init(trigger: Int, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = CGFloat(trigger)
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public init(animatableData: CGFloat, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = animatableData
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amplitude * sin(animatableData * .pi * 2 * shakesPerUnit)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

private struct EditorialShakeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let trigger: Int
    let amplitude: CGFloat

    func body(content: Content) -> some View {
        content
            .modifier(
                EditorialShakeEffect(
                    trigger: reduceMotion ? 0 : trigger,
                    amplitude: amplitude
                )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.gentleShake, reduceMotion: reduceMotion),
                value: trigger
            )
    }
}

public extension View {
    /// Applies a gentle, non-punitive Brilliant-style horizontal spring shake when `trigger` increments.
    /// Automatically disables motion when `@Environment(\.accessibilityReduceMotion)` is enabled.
    func editorialShake(trigger: Int, amplitude: CGFloat = 7) -> some View {
        modifier(EditorialShakeModifier(trigger: trigger, amplitude: amplitude))
    }
}

// MARK: - Studio Architectural Motion Primitives (GPU-Composited, 60/120fps, Reduce-Motion Aware)

/// Subtle GPU-composited content-change settle modifier driven by `EditorialMotion.heroMorph`.
/// Makes switching chapters, patterns, Hackage symbols, scenarios, or cards feel weightlessly choreographed
/// without ever slowing down rapid browsing. Automatically degrades to an instant swap under Reduce Motion.
public struct StudioArchitecturalSettle<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let offsetY: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.offsetY = offsetY
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: offsetY)),
                            removal: .opacity
                        )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Crisp GPU-composited directional slide transition (`±14pt` + opacity) for stepping forward (`direction >= 0`)
/// or backward (`direction < 0`) in Reduction Lab expressions and Flashcard decks.
/// Falls back to a calm opacity crossfade when `reduceMotion` is enabled.
public struct StudioDirectionalSlideTransition: Transition {
    public let direction: Int
    public let distance: CGFloat
    public let reduceMotion: Bool

    public init(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) {
        self.direction = direction
        self.distance = distance
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let xOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * distance
            case .identity:
                return 0
            case .didDisappear:
                return -sign * distance
            }
        }()

        content
            .offset(x: xOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }

    /// Convenience `AnyTransition` bridge for contexts that compose with `AnyTransition`.
    public static func anyTransition(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: sign * distance)),
            removal: .opacity.combined(with: .offset(x: -sign * distance))
        )
    }
}

/// Modifier pairing `.id(key)` + `StudioDirectionalSlideTransition` inside a top-leading `ZStack`,
/// reading `@Environment(\.accessibilityReduceMotion)` automatically.
public struct StudioDirectionalSlideModifier<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let direction: Int
    public let distance: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.direction = direction
        self.distance = distance
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    StudioDirectionalSlideTransition(
                        direction: direction,
                        distance: distance,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

public extension View {
    /// Applies a subtle GPU-composited architectural settle (`+6pt` vertical fade-in, pure fade-out)
    /// driven by `EditorialMotion.heroMorph` whenever `key` changes.
    func studioArchitecturalSettle<Key: Hashable>(
        _ key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(StudioArchitecturalSettle(key: key, offsetY: offsetY, animation: animation))
    }

    /// Applies a crisp GPU-composited directional slide (`±14pt` + opacity) whenever `key` changes.
    /// Pass `direction >= 0` (`+1`) for forward motion (right-to-left) and `direction < 0` (`-1`) for backward motion.
    func studioDirectionalSlide<Key: Hashable>(
        _ key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(
            StudioDirectionalSlideModifier(
                key: key,
                direction: direction,
                distance: distance,
                animation: animation
            )
        )
    }
}

// MARK: - Brilliant Segmented Progress Track

public struct EditorialSegmentedProgressTrack: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let total: Int
    public let completedIndices: Set<Int>
    public let activeIndex: Int?
    public let compact: Bool

    public init(
        total: Int,
        completedIndices: Set<Int>,
        activeIndex: Int? = nil,
        compact: Bool = false
    ) {
        self.total = max(total, 0)
        self.completedIndices = completedIndices
        self.activeIndex = activeIndex
        self.compact = compact
    }

    public var body: some View {
        if total > 0 {
            let segmentSpacing: CGFloat = total > 10 ? 3 : (compact ? 4 : 5)
            let segmentHeight: CGFloat = compact ? 5 : 6

            HStack(spacing: segmentSpacing) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index

                    Capsule(style: .continuous)
                        .fill(segmentFill(isCompleted: isCompleted, isActive: isActive))
                        .frame(maxWidth: .infinity)
                        .frame(height: segmentHeight)
                        .scaleEffect(y: (!reduceMotion && isActive) ? 1.24 : 1.0, anchor: .center)
                        .overlay {
                            if isActive && !isCompleted {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.accent.opacity(0.45), lineWidth: 0.75)
                            } else if !isCompleted && !isActive && palette.isHighContrast {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
                            }
                        }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: completedIndices
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: activeIndex
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
            .accessibilityValue("已完成 \(completedIndices.count) / \(total)")
        }
    }

    private func segmentFill(isCompleted: Bool, isActive: Bool) -> Color {
        if isCompleted {
            return palette.jade
        }
        if isActive {
            return palette.accent
        }
        return palette.linen
    }
}

// MARK: - SwiftUI Path Helpers for Precomputed Typeclass DAG Edges

public extension PrecomputedTypeclassEdge {
    var curvePath: Path {
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: control1, control2: control2)
        return path
    }

    var arrowPath: Path {
        var path = Path()
        path.move(to: arrowTip)
        path.addLine(to: arrowLeft)
        path.addLine(to: arrowRight)
        path.closeSubpath()
        return path
    }
}
