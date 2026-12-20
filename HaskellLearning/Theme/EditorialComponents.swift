import SwiftUI
import UIKit

// MARK: - Static Editorial Brand Mark (Zero Idle Animation)

/// Calm, static geometric `λ` editorial medallion replacing spinning/pulsing entry animations.
public struct EditorialStaticBrandMark: View {
    @Environment(\.editorialPalette) private var palette

    public var size: CGFloat

    public init(size: CGFloat = 36) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(palette.accentTint)
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.72 : 0.34), lineWidth: 1)
            Text("λ")
                .font(.system(size: size * 0.56, weight: .semibold, design: .serif))
                .foregroundStyle(palette.accent)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified iPadOS Editorial Catalog / Directory System

/// Unified master-detail split layout used across Reduction, Hackage, Typeclass, and Mastery
/// so every directory in the app shares identical proportions, surfaces, and compact-mode ergonomics.
public struct EditorialCatalogLayout<Sidebar: View, Detail: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public let sidebarWidth: CGFloat
    public let compactTitle: String
    public let compactSelectionTitle: String?
    private let externalSheetPresented: Binding<Bool>?
    private let sidebar: Sidebar
    private let detail: Detail

    @State private var internalSheetPresented: Bool = false

    public init(
        sidebarWidth: CGFloat = EditorialMetrics.catalogWidth,
        compactTitle: String = "目录",
        compactSelectionTitle: String? = nil,
        isCompactCatalogPresented: Binding<Bool>? = nil,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) {
        self.sidebarWidth = sidebarWidth
        self.compactTitle = compactTitle
        self.compactSelectionTitle = compactSelectionTitle
        self.externalSheetPresented = isCompactCatalogPresented
        self.sidebar = sidebar()
        self.detail = detail()
    }

    private var sheetBinding: Binding<Bool> {
        externalSheetPresented ?? $internalSheetPresented
    }

    public var body: some View {
        if horizontalSizeClass == .regular {
            HStack(spacing: 0) {
                sidebar
                    .frame(width: sidebarWidth)
                    .frame(maxHeight: .infinity)
                    .background(palette.folio)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: palette.isHighContrast ? 1.5 : 1)
                    .accessibilityHidden(true)

                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvas)
            }
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        sheetBinding.wrappedValue = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sidebar.left")
                                .font(.caption.weight(.semibold))
                            Text(compactTitle)
                                .font(EditorialFonts.captionProse)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)

                    if let selection = compactSelectionTitle, !selection.isEmpty {
                        Text(selection)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.folio)

                HairlineDivider()

                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvas)
            }
            .sheet(isPresented: sheetBinding) {
                NavigationStack {
                    sidebar
                        .background(palette.folio.ignoresSafeArea())
                        .navigationTitle(compactTitle)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("完成") {
                                    sheetBinding.wrappedValue = false
                                }
                                .hoverEffect(.highlight)
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }
}

/// Unified header bar pinned at the top of every catalog/directory pane.
public struct EditorialCatalogHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let eyebrow: String?
    public let title: String
    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                            .lineLimit(1)
                    }

                    Text(title)
                        .font(EditorialFonts.cardTitle)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                accessory
            }

            if let progress {
                GeometryReader { proxy in
                    let clamped = min(max(progress, 0.0), 1.0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(0, proxy.size.width * clamped))
                    }
                }
                .frame(height: 3.5)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(palette.folio)
    }
}

public extension EditorialCatalogHeader where Accessory == EmptyView, Controls == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil, progress: Double? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension EditorialCatalogHeader where Controls == EmptyView {
    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension EditorialCatalogHeader where Accessory == EmptyView {
    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Unified crisp search input for all catalog/directory views.
public struct EditorialCatalogSearchBar: View {
    @Environment(\.editorialPalette) private var palette

    @Binding public var text: String
    public let placeholder: String

    @FocusState private var isFocused: Bool

    public init(text: Binding<String>, placeholder: String = "搜索…") {
        self._text = text
        self.placeholder = placeholder
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isFocused ? palette.accent : palette.hairline,
                    lineWidth: isFocused ? 1.25 : 1
                )
        )
    }
}

/// Filter option descriptor for `EditorialCatalogFilterStrip`.
public struct EditorialCatalogFilterOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let count: Int?
    public let systemImage: String?

    public init(id: String, title: String, count: Int? = nil, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }
}

/// Single tactile filter chip used inside catalog headers and toolbars.
public struct EditorialCatalogFilterChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let count: Int?
    public let systemImage: String?
    public let isSelected: Bool
    public let action: () -> Void

    public init(
        title: String,
        count: Int? = nil,
        systemImage: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            if reduceMotion {
                action()
            } else {
                withAnimation(EditorialMotion.quick) {
                    action()
                }
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                }
                Text(title)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.monoBadge)
                        .opacity(isSelected ? 0.9 : 0.72)
                }
            }
            .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: 0x0F1115) : Color(hex: 0xFCFBF8)) : palette.secondaryInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isSelected ? palette.accent : palette.linen)
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : palette.hairline, lineWidth: 0.75)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified catalog filter pills.
public struct EditorialCatalogFilterStrip: View {
    public let options: [EditorialCatalogFilterOption]
    @Binding public var selection: String

    public init(options: [EditorialCatalogFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    EditorialCatalogFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id
                    ) {
                        selection = option.id
                    }
                }
            }
        }
    }
}

/// Unified uppercase section header inside every catalog list.
public struct EditorialCatalogSectionHeader: View {
    @Environment(\.editorialPalette) private var palette

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .textCase(.uppercase)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 3)
    }
}

/// Signature unified catalog/directory row shared across RootShell, Reader, Reduction, Hackage, Typeclass, and Mastery.
/// Features a 3pt active accent bookmark bar, optional leading slot, crisp title/subtitle/tags, optional trailing slot,
/// zero shadows, zero blur layers, and native iPadOS hover feedback.
public struct EditorialCatalogRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let tags: [String]
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        tags: [String] = [],
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.tags = tags
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button {
            if reduceMotion {
                action()
            } else {
                withAnimation(EditorialMotion.quick) {
                    action()
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 10) {
                // Active 3pt editorial bookmark indicator
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(isSelected ? palette.accent : Color.clear)
                    .frame(width: 3)
                    .padding(.vertical, 4)
                    .accessibilityHidden(true)

                leading

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(isMonospacedTitle ? EditorialFonts.codeInline : EditorialFonts.captionProse)
                        .fontWeight(EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ))
                        .foregroundStyle(isSelected ? palette.ink : palette.secondaryInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                            .multilineTextAlignment(.leading)
                    }

                    if !tags.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(tags.prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(isSelected ? palette.folio.opacity(0.75) : palette.linen)
                                    )
                            }
                        }
                        .padding(.top, 1)
                    }
                }

                Spacer(minLength: 4)

                trailing
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.catalogRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.catalogRowCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? palette.accent.opacity(palette.isHighContrast ? 0.80 : 0.36) : Color.clear,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.catalogRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension EditorialCatalogRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        tags: [String] = [],
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            tags: tags,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension EditorialCatalogRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        tags: [String] = [],
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            tags: tags,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension EditorialCatalogRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        tags: [String] = [],
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            tags: tags,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact monospace numeral/code badge for the leading slot of `EditorialCatalogRow` (e.g., "01", "P1", "λ").
public struct EditorialCatalogIndexBadge: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public let isSelected: Bool
    public let isCompleted: Bool

    public init(_ text: String, isSelected: Bool = false, isCompleted: Bool = false) {
        self.text = text
        self.isSelected = isSelected
        self.isCompleted = isCompleted
    }

    public var body: some View {
        Text(text)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accent
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.folio
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state view for catalog search/filter misses.
public struct EditorialEmptyCatalogState: View {
    @Environment(\.editorialPalette) private var palette

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String,
        resetLabel: String? = "重置筛选",
        onReset: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.captionProse)
                .fontWeight(.semibold)
                .foregroundStyle(palette.ink)

            Text(message)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if let resetLabel, let onReset {
                Button(resetLabel, action: onReset)
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Cached Lightweight Haskell Syntax Highlighter

/// Thread-safe, cache-backed Haskell syntax highlighter.
/// Avoids running regex or tokenizers repeatedly inside `var body` during scrolling.
public enum HaskellSyntaxHighlighter {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var darkCache: [String: AttributedString] = [:]
        var lightCache: [String: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxEntries = 320

    private static let keywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding",
        "data", "newtype", "type", "class", "instance", "deriving", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall",
        "infix", "infixl", "infixr", "family", "default"
    ]

    public static func highlight(_ code: String, onDarkWell: Bool = true) -> AttributedString {
        guard !code.isEmpty else { return AttributedString("") }

        cache.lock.lock()
        if let hit = onDarkWell ? cache.darkCache[code] : cache.lightCache[code] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let rendered = buildHighlighted(code, onDarkWell: onDarkWell)

        cache.lock.lock()
        if onDarkWell {
            if cache.darkCache.count >= maxEntries { cache.darkCache.removeAll(keepingCapacity: true) }
            cache.darkCache[code] = rendered
        } else {
            if cache.lightCache.count >= maxEntries { cache.lightCache.removeAll(keepingCapacity: true) }
            cache.lightCache[code] = rendered
        }
        cache.lock.unlock()

        return rendered
    }

    private static func buildHighlighted(_ code: String, onDarkWell: Bool) -> AttributedString {
        let baseColor = onDarkWell ? Color(hex: 0xE8ECF2) : Color(hex: 0x1A1B1E)
        let keywordColor = onDarkWell ? Color(hex: 0x74BFB2) : Color(hex: 0x1E5A50)
        let typeColor = onDarkWell ? Color(hex: 0xE7B882) : Color(hex: 0x9B4B22)
        let stringColor = onDarkWell ? Color(hex: 0x98D2A4) : Color(hex: 0x266A4A)
        let commentColor = onDarkWell ? Color(hex: 0x8690A0) : Color(hex: 0x767B86)
        let numberColor = onDarkWell ? Color(hex: 0xC8A8F0) : Color(hex: 0x6A3D9A)

        var result = AttributedString(code)
        result.foregroundColor = baseColor

        let chars = Array(code)
        let indices = Array(code.indices) + [code.endIndex]
        let n = chars.count
        var i = 0

        func apply(_ color: Color, start: Int, end: Int, bold: Bool = false) {
            let sIdx = indices[start]
            let eIdx = indices[end]
            if let attrStart = AttributedString.Index(sIdx, within: result),
               let attrEnd = AttributedString.Index(eIdx, within: result),
               attrStart < attrEnd {
                result[attrStart..<attrEnd].foregroundColor = color
                if bold {
                    result[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
                }
            }
        }

        while i < n {
            let c = chars[i]

            // Line comment `-- ...`
            if c == "-", i + 1 < n, chars[i + 1] == "-" {
                let start = i
                while i < n && chars[i] != "\n" { i += 1 }
                apply(commentColor, start: start, end: i)
                continue
            }

            // String literal `"..."`
            if c == "\"" {
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\", i + 1 < n {
                        i += 2
                        continue
                    }
                    if chars[i] == "\"" {
                        i += 1
                        break
                    }
                    i += 1
                }
                apply(stringColor, start: start, end: i)
                continue
            }

            // Identifier / Keyword / Type constructor
            if c.isLetter || c == "_" {
                let start = i
                i += 1
                while i < n && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let token = String(chars[start..<i])
                if keywords.contains(token) {
                    apply(keywordColor, start: start, end: i, bold: true)
                } else if let first = token.first, first.isUppercase {
                    apply(typeColor, start: start, end: i)
                }
                continue
            }

            // Numeric literal
            if c.isNumber {
                let start = i
                i += 1
                while i < n && (chars[i].isNumber || chars[i] == ".") {
                    i += 1
                }
                apply(numberColor, start: start, end: i)
                continue
            }

            i += 1
        }

        return result
    }
}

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

    @State private var didCopy: Bool = false

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell"
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
    }

    public init(snippet: CodeSnippet) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell"
        )
    }

    private var visibleCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    public var body: some View {
        let highlighted = languageLabel.lowercased().contains("haskell")
            ? HaskellSyntaxHighlighter.highlight(visibleCode, onDarkWell: true)
            : AttributedString(visibleCode)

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
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(didCopy ? "已复制代码" : "复制代码")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.035))

            Rectangle()
                .fill(Color.white.opacity(palette.isHighContrast ? 0.24 : 0.10))
                .frame(height: 1)

            // Horizontally scrollable code well
            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Optional expected output, type note, or explanation footer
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
                        : Color(hex: 0x1A1B1E, alpha: palette.isHighContrast ? 0.45 : 0.18),
                    lineWidth: palette.isHighContrast ? 1.5 : 1
                )
        )
        .draggable(code)
        .contextMenu {
            Button("复制代码", systemImage: "doc.on.doc") {
                copyCode()
            }
        }
    }

    private func copyCode() {
        UIPasteboard.general.string = code
        if reduceMotion {
            didCopy = true
        } else {
            withAnimation(EditorialMotion.quick) {
                didCopy = true
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run {
                if reduceMotion {
                    didCopy = false
                } else {
                    withAnimation(EditorialMotion.quick) {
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

    @State private var copiedRightCode: Bool = false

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

                if !isWrong {
                    Button {
                        UIPasteboard.general.string = code
                        copiedRightCode = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            await MainActor.run { copiedRightCode = false }
                        }
                    } label: {
                        Label(copiedRightCode ? "已复制" : "复制", systemImage: copiedRightCode ? "checkmark" : "doc.on.doc")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("复制地道写法")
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
            ZStack {
                Circle()
                    .fill(palette.verifiedTint)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.verified)
            }
            .frame(width: 36, height: 36)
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
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.verified.opacity(palette.isHighContrast ? 0.80 : 0.42), lineWidth: palette.isHighContrast ? 1.5 : 1.25)
        )
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("验证达成：\(message)")
    }
}
