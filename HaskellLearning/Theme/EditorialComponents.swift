import SwiftUI
import UIKit

// MARK: - Editorial Badge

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
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .fill(backgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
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
        case .neutral: return palette.linen
        case .accent: return palette.accentTint
        case .warn: return palette.warnTint
        case .fault: return palette.faultTint
        case .verified: return palette.verifiedTint
        }
    }

    private var borderColor: Color {
        switch tone {
        case .neutral: return palette.hairline
        case .accent: return palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.30)
        case .warn: return palette.warn.opacity(palette.isHighContrast ? 0.65 : 0.32)
        case .fault: return palette.fault.opacity(palette.isHighContrast ? 0.65 : 0.32)
        case .verified: return palette.verified.opacity(palette.isHighContrast ? 0.65 : 0.32)
        }
    }
}

// MARK: - Hairline Divider

public struct HairlineDivider: View {
    @Environment(\.editorialPalette) private var palette

    public var structural: Bool

    public init(structural: Bool = false) {
        self.structural = structural
    }

    public var body: some View {
        Rectangle()
            .fill(structural ? palette.structuralRule : palette.hairline)
            .frame(height: palette.isHighContrast ? 1.5 : 1.0)
            .accessibilityHidden(true)
    }
}

// MARK: - Editorial Section Header

public struct EditorialSectionHeader<Accessory: View>: View {
    @Environment(\.editorialPalette) private var palette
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                    }

                    Text(title)
                        .font(EditorialFonts.sectionHeading)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 8)

                accessory
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
            }

            HairlineDivider()
                .padding(.top, 2)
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

// MARK: - Code Plate View

public struct CodePlateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String?
    public let code: String
    public let displayCode: String?
    public let description: String?
    public let expectedOutput: String?
    public let typeQuery: String?
    public let languageLabel: String
    public let onRunInGhci: ((String) -> Void)?
    public let onCheckType: ((String) -> Void)?

    @State private var didCopy: Bool = false

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell",
        onRunInGhci: ((String) -> Void)? = nil,
        onCheckType: ((String) -> Void)? = nil
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
        self.onRunInGhci = onRunInGhci
        self.onCheckType = onCheckType
    }

    public init(
        snippet: CodeSnippet,
        onRunInGhci: ((String) -> Void)? = nil,
        onCheckType: ((String) -> Void)? = nil
    ) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell",
            onRunInGhci: onRunInGhci,
            onCheckType: onCheckType
        )
    }

    private var visibleCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    private var effectiveTypeExpression: String {
        if let typeQuery, !typeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return typeQuery
        }
        return code
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Plate Header Bar
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(languageLabel)
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(palette.codeAccent.opacity(0.16))
                        )

                    if let title, !title.isEmpty {
                        Text(title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                            .foregroundStyle(palette.codeInk)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                // Copy action
                Button(action: copyCode) {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(didCopy ? palette.codeAccent : palette.codeMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(didCopy ? "已复制 Haskell 代码" : "复制 Haskell 代码")

                // Optional :t Type Query
                if let onCheckType {
                    Button {
                        onCheckType(effectiveTypeExpression)
                    } label: {
                        Text(":t 类型")
                            .font(EditorialFonts.codeCaption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.codeInk)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.white.opacity(0.09))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("在 GHCi 中查询类型")
                }

                // Optional Run in GHCi Primary Action
                if let onRunInGhci {
                    Button {
                        onRunInGhci(code)
                    } label: {
                        Label("在 GHCi 运行", systemImage: "play.fill")
                            .font(EditorialFonts.codeCaption)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color(hex: "#0F1115"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(palette.codeAccent)
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("在 GHCi 中运行此段 Haskell 代码")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.035))

            Rectangle()
                .fill(Color.white.opacity(palette.isHighContrast ? 0.24 : 0.10))
                .frame(height: 1)

            // Horizontally scrollable code well
            ScrollView(.horizontal, showsIndicators: true) {
                Text(visibleCode)
                    .font(EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Optional expected output or explanation footer
            if (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true)) ||
                (description != nil && !(description?.isEmpty ?? true)) {
                Rectangle()
                    .fill(Color.white.opacity(palette.isHighContrast ? 0.20 : 0.08))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 6) {
                    if let expectedOutput, !expectedOutput.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Text("输出")
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.codeAccent)
                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(expectedOutput)
                                    .font(EditorialFonts.codeCaption)
                                    .foregroundStyle(palette.codeInk.opacity(0.92))
                                    .textSelection(.enabled)
                            }
                        }
                    }

                    if let description, !description.isEmpty {
                        Text(description)
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.codeMuted)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.02))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isDark
                        ? palette.structuralRule
                        : Color(hex: "#1A1B1E").opacity(palette.isHighContrast ? 0.45 : 0.18),
                    lineWidth: palette.isHighContrast ? 1.5 : 1
                )
        )
        .draggable(code)
        .contextMenu {
            Button("复制代码", systemImage: "doc.on.doc") {
                copyCode()
            }
            if let onRunInGhci {
                Button("在 GHCi 运行", systemImage: "play.fill") {
                    onRunInGhci(code)
                }
            }
            if let onCheckType {
                Button("查询 :t 类型", systemImage: "info.circle") {
                    onCheckType(effectiveTypeExpression)
                }
            }
        }
    }

    private func copyCode() {
        UIPasteboard.general.string = code
        if reduceMotion {
            didCopy = true
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                didCopy = true
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run {
                if reduceMotion {
                    didCopy = false
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        didCopy = false
                    }
                }
            }
        }
    }
}

// MARK: - Pitfall Callout View

public struct PitfallCalloutView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let bodyText: String
    public let wrongCode: String?
    public let rightCode: String?
    public let onRunRightCode: ((String) -> Void)?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil,
        onRunRightCode: ((String) -> Void)? = nil
    ) {
        self.title = title
        self.bodyText = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
        self.onRunRightCode = onRunRightCode
    }

    public init(
        pitfall: PitfallCallout,
        onRunRightCode: ((String) -> Void)? = nil
    ) {
        self.init(
            title: pitfall.title,
            body: pitfall.body,
            wrongCode: pitfall.wrongCode,
            rightCode: pitfall.rightCode,
            onRunRightCode: onRunRightCode
        )
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // 3pt Terracotta editorial left bar
            Rectangle()
                .fill(palette.warn)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(palette.warn)
                        .accessibilityHidden(true)

                    Text("易错点 · \(title)")
                        .font(EditorialFonts.cardTitle)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)
                }

                Text(bodyText)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5)

                if hasContrastCode {
                    contrastCodeSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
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
        let accent = isWrong ? palette.fault : palette.verified
        let tint = isWrong ? palette.faultTint : palette.verifiedTint

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(label, systemImage: isWrong ? "xmark.circle" : "checkmark.circle")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(accent)

                Spacer(minLength: 6)

                if !isWrong, let onRunRightCode {
                    Button {
                        onRunRightCode(code)
                    } label: {
                        Label("运行", systemImage: "play.fill")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("在 GHCi 中运行地道写法")
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .fill(tint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(accent.opacity(palette.isHighContrast ? 0.65 : 0.28), lineWidth: palette.isHighContrast ? 1.25 : 1)
        )
        .draggable(code)
    }
}

// MARK: - Celebration Toast Banner

public struct CelebrationToastBanner: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let message: String
    public let onDismiss: () -> Void

    public init(message: String, onDismiss: @escaping () -> Void) {
        self.message = message
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(spacing: 12) {
            LottieAnimationView(
                name: "chapter_complete_seal",
                loopMode: .playOnce,
                isDarkTheme: palette.isDark
            )
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("验证达成")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.verified)

                Text(message)
                    .font(EditorialFonts.captionProse)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("关闭提示")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.folio)
                .shadow(color: Color.black.opacity(palette.isDark ? 0.35 : 0.12), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.verified.opacity(palette.isHighContrast ? 0.75 : 0.35), lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("验证达成：\(message)")
    }
}
