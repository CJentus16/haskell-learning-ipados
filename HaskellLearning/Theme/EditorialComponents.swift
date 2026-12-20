import SwiftUI
import UIKit

// MARK: - Cached O(n) Inline Markdown Renderer (Zero Raw Backticks)

/// Thread-safe, cache-backed O(n) inline Markdown parser supporting `` `inline code` `` and `**bold**`.
/// Intentionally leaves single `*` untouched so Haskell kind signatures (`* -> *`) and multiplication stay pristine.
public enum EditorialInlineMarkdown {
    private struct CacheKey: Hashable, Sendable {
        let text: String
        let theme: ReaderTheme
        let isHighContrast: Bool
        let codeSizeBucket: Int
        let showCodeBackground: Bool
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var entries: [CacheKey: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxEntries = 1024

    public static func render(
        _ text: String,
        palette: EditorialPalette,
        codePointSize: CGFloat = 14.5,
        showCodeBackground: Bool = true
    ) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("") }

        // Fast path: if text has neither backtick nor `**`, skip tokenization and cache overhead.
        if !text.contains("`") && !text.contains("**") {
            return AttributedString(text)
        }

        let key = CacheKey(
            text: text,
            theme: palette.theme,
            isHighContrast: palette.isHighContrast,
            codeSizeBucket: Int((codePointSize * 2).rounded()),
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if let hit = cache.entries[key] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let built = buildAttributed(
            text,
            palette: palette,
            codePointSize: codePointSize,
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if cache.entries.count >= maxEntries {
            cache.entries.removeAll(keepingCapacity: true)
        }
        cache.entries[key] = built
        cache.lock.unlock()

        return built
    }

    private static func buildAttributed(
        _ input: String,
        palette: EditorialPalette,
        codePointSize: CGFloat,
        showCodeBackground: Bool
    ) -> AttributedString {
        let chars = Array(input)
        let n = chars.count
        var result = AttributedString()
        var plainBuffer = ""
        var i = 0

        func flushPlain(bold: Bool = false) {
            guard !plainBuffer.isEmpty else { return }
            var run = AttributedString(plainBuffer)
            if bold {
                run.inlinePresentationIntent = .stronglyEmphasized
            }
            result.append(run)
            plainBuffer.removeAll(keepingCapacity: true)
        }

        func appendCode(_ code: String, bold: Bool = false) {
            // Use narrow no-breaking space + word joiners so CoreText never orphans a colored space on the previous line.
            let content = showCodeBackground ? "\u{202F}\u{2060}\(code)\u{2060}\u{202F}" : code
            var run = AttributedString(content)
            run.font = .system(
                size: codePointSize,
                weight: bold ? .semibold : .medium,
                design: .monospaced
            )
            run.foregroundColor = palette.inlineCodeInk
            if showCodeBackground {
                run.backgroundColor = palette.inlineCodeBackground
            }
            result.append(run)
        }

        while i < n {
            let c = chars[i]

            // Inline code span: `...`
            if c == "`" {
                var j = i + 1
                while j < n && chars[j] != "`" {
                    j += 1
                }
                if j < n && j > i + 1 {
                    flushPlain()
                    let codeText = String(chars[(i + 1)..<j])
                    appendCode(codeText)
                    i = j + 1
                    continue
                }
            }

            // Bold span: **...** (supports nested `code` inside bold)
            if c == "*", i + 1 < n, chars[i + 1] == "*" {
                var j = i + 2
                var foundClose = false
                while j + 1 < n {
                    if chars[j] == "*" && chars[j + 1] == "*" {
                        foundClose = true
                        break
                    }
                    j += 1
                }
                if foundClose && j > i + 2 {
                    flushPlain()
                    var k = i + 2
                    var boldPlain = ""
                    while k < j {
                        if chars[k] == "`" {
                            var endTick = k + 1
                            while endTick < j && chars[endTick] != "`" {
                                endTick += 1
                            }
                            if endTick < j && endTick > k + 1 {
                                if !boldPlain.isEmpty {
                                    var bRun = AttributedString(boldPlain)
                                    bRun.inlinePresentationIntent = .stronglyEmphasized
                                    result.append(bRun)
                                    boldPlain.removeAll(keepingCapacity: true)
                                }
                                appendCode(String(chars[(k + 1)..<endTick]), bold: true)
                                k = endTick + 1
                                continue
                            }
                        }
                        boldPlain.append(chars[k])
                        k += 1
                    }
                    if !boldPlain.isEmpty {
                        var bRun = AttributedString(boldPlain)
                        bRun.inlinePresentationIntent = .stronglyEmphasized
                        result.append(bRun)
                    }
                    i = j + 2
                    continue
                }
            }

            plainBuffer.append(c)
            i += 1
        }

        flushPlain()
        return result
    }
}

/// Drop-in SwiftUI text component that renders `` `inline code` `` and `**bold**` cleanly with O(n) caching.
public struct EditorialInlineText: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public var font: Font
    public var color: Color?
    public var codePointSize: CGFloat
    public var lineSpacing: CGFloat
    public var lineLimit: Int?
    public var alignment: TextAlignment
    public var showCodeBackground: Bool

    public init(
        _ text: String,
        font: Font = EditorialFonts.bodyProse,
        color: Color? = nil,
        codePointSize: CGFloat = 14.5,
        lineSpacing: CGFloat = 4,
        lineLimit: Int? = nil,
        alignment: TextAlignment = .leading,
        showCodeBackground: Bool = true
    ) {
        self.text = text
        self.font = font
        self.color = color
        self.codePointSize = codePointSize
        self.lineSpacing = lineSpacing
        self.lineLimit = lineLimit
        self.alignment = alignment
        self.showCodeBackground = showCodeBackground
    }

    public var body: some View {
        Text(
            EditorialInlineMarkdown.render(
                text,
                palette: palette,
                codePointSize: codePointSize,
                showCodeBackground: showCodeBackground
            )
        )
        .font(font)
        .foregroundStyle(color ?? palette.ink)
        .lineSpacing(lineSpacing)
        .lineLimit(lineLimit)
        .multilineTextAlignment(alignment)
    }
}

// MARK: - Custom Metal Shader Surfaces (iPadOS 17.0+ `StudioShaders.metal`)

/// Static tactile paper / obsidian micro-grain backdrop powered by `studioPaperGrain` in `StudioShaders.metal`.
/// Apply ONCE behind a workspace or `ScrollView` — never inside scrolling list cells.
public struct StudioCanvasBackdrop: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var baseColor: Color?
    public var grainIntensity: Float?

    public init(baseColor: Color? = nil, grainIntensity: Float? = nil) {
        self.baseColor = baseColor
        self.grainIntensity = grainIntensity
    }

    private var resolvedIntensity: Float {
        if let grainIntensity { return grainIntensity }
        if palette.isHighContrast { return 0.0 }
        switch palette.theme {
        case .light: return 0.015
        case .paper: return 0.028
        case .dark: return 0.020
        }
    }

    public var body: some View {
        let fill = baseColor ?? palette.canvas
        if #available(iOS 17.0, *), resolvedIntensity > 0.0005 {
            fill
                .colorEffect(
                    ShaderLibrary.default.studioPaperGrain(.float(resolvedIntensity))
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            fill
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Animatable modifier driving `constellationField` in `StudioShaders.metal` at 120fps on the GPU.
private struct ConstellationFieldModifier: ViewModifier, Animatable {
    var focusX: Double
    var focusY: Double
    var phase: Double
    let accent: StudioRGBA
    let secondary: StudioRGBA
    let isDark: Bool

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { AnimatablePair(AnimatablePair(focusX, focusY), phase) }
        set {
            focusX = newValue.first.first
            focusY = newValue.first.second
            phase = newValue.second
        }
    }

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.visualEffect { effectContent, proxy in
                effectContent.colorEffect(
                    ShaderLibrary.default.constellationField(
                        .float2(Float(max(proxy.size.width, 1)), Float(max(proxy.size.height, 1))),
                        .float2(Float(focusX), Float(focusY)),
                        .float4(accent.r, accent.g, accent.b, accent.a),
                        .float4(secondary.r, secondary.g, secondary.b, secondary.a),
                        .float(isDark ? 1.0 : 0.0),
                        .float(Float(phase))
                    )
                )
            }
        } else {
            content
        }
    }
}

/// Interactive architectural lighting field backed by `constellationField` in `StudioShaders.metal`.
/// Smoothly tracks normalized `focus` (0...1) via SwiftUI spring animation with zero idle timers.
public struct ConstellationShaderSurface: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let focus: CGPoint
    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?
    public let phase: Double

    public init(
        focus: CGPoint = CGPoint(x: 0.5, y: 0.45),
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil,
        phase: Double = 0.0
    ) {
        self.focus = focus
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
        self.phase = phase
    }

    public var body: some View {
        let accent = accentColor?.studioRGBA ?? palette.accentRGBA
        let secondary = secondaryColor?.studioRGBA ?? palette.vermilionRGBA
        let effectivePhase = reduceMotion ? 0.0 : phase

        (baseColor ?? palette.canvas)
            .modifier(
                ConstellationFieldModifier(
                    focusX: Double(focus.x),
                    focusY: Double(focus.y),
                    phase: effectivePhase,
                    accent: accent,
                    secondary: secondary,
                    isDark: palette.isDark
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Animatable modifier driving `spectralSheen` in `StudioShaders.metal` at 120fps on the GPU.
private struct SpectralSheenModifier: ViewModifier, Animatable {
    var angle: Double
    var intensity: Double
    let isDark: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angle, intensity) }
        set {
            angle = newValue.first
            intensity = newValue.second
        }
    }

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *), intensity > 0.001 {
            content.visualEffect { effectContent, proxy in
                effectContent.colorEffect(
                    ShaderLibrary.default.spectralSheen(
                        .float2(Float(max(proxy.size.width, 1)), Float(max(proxy.size.height, 1))),
                        .float(Float(angle)),
                        .float(Float(intensity)),
                        .float(isDark ? 1.0 : 0.0)
                    )
                )
            }
        } else {
            content
        }
    }
}

public extension View {
    /// Applies a pure-GPU tactile refractive sheen directly to an opaque surface (e.g. Flashcard face or Hero plate).
    func spectralSheen(angle: Double, intensity: Double = 0.72) -> some View {
        modifier(SpectralSheenAdaptiveModifier(angle: angle, intensity: intensity))
    }
}

private struct SpectralSheenAdaptiveModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let angle: Double
    let intensity: Double

    func body(content: Content) -> some View {
        let effectiveIntensity = reduceMotion ? min(intensity * 0.25, 0.22) : intensity
        let effectiveAngle = reduceMotion ? 0.35 : angle
        content.modifier(
            SpectralSheenModifier(
                angle: effectiveAngle,
                intensity: effectiveIntensity,
                isDark: palette.isDark
            )
        )
    }
}

/// Standalone non-interactive refractive sheen overlay powered by `spectralSheen` in `StudioShaders.metal`.
/// Ideal for `.overlay { SpectralSheenOverlay(angle: flipAngle, intensity: 0.75) }` on clipped cards & selected nodes.
public struct SpectralSheenOverlay: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let angle: Double
    public let intensity: Double

    public init(angle: Double = 0.35, intensity: Double = 0.72) {
        self.angle = angle
        self.intensity = intensity
    }

    public var body: some View {
        let effectiveIntensity = reduceMotion ? min(intensity * 0.25, 0.22) : intensity
        let effectiveAngle = reduceMotion ? 0.35 : angle

        Color(white: palette.isDark ? 0.0 : 0.5)
            .modifier(
                SpectralSheenModifier(
                    angle: effectiveAngle,
                    intensity: effectiveIntensity,
                    isDark: palette.isDark
                )
            )
            .blendMode(palette.isDark ? .screen : .softLight)
            .opacity(palette.isDark ? 0.92 : 0.78)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Unified Studio Appearance Control (Identical Across All 6 Modules)

/// Single unified appearance button shared across Reader, Reduction, Typeclass, Hackage, Patterns & Flashcards.
/// Opens the minimal `StudioAppearancePopover` (3 tactile surfaces + 1 compact `A- / 标准 / A+` scale).
public struct StudioAppearanceButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var isPresented: Bool = false

    public init() {}

    public var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "textformat.size")
                .font(.body.weight(.medium))
        }
        .hoverEffect(.highlight)
        .accessibilityLabel("外观与字号")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            StudioAppearancePopover()
                .environment(store)
                .environment(\.editorialPalette, palette)
                .presentationCompactAdaptation(.popover)
        }
        .onAppear {
            if store.debugShowAppearancePopover {
                store.debugShowAppearancePopover = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    isPresented = true
                }
            }
        }
        .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
            if shouldShow {
                store.debugShowAppearancePopover = false
                isPresented = true
            }
        }
    }
}

/// Minimal, cohesive Apple Studio appearance popover:
///   1. Three tactile surface swatches (`柔白 / 暖纸 / 墨夜`)
///   2. One compact 3-step typography size bar (`A-  标准  A+`)
public struct StudioAppearancePopover: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public init() {}

    private var activeTheme: ReaderTheme {
        palette.theme
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 1. Surface swatches (柔白 / 暖纸 / 墨夜)
            HStack(spacing: 10) {
                ForEach(ReaderAppearance.studioSwatches) { swatch in
                    surfaceSwatchButton(swatch)
                }
            }

            HairlineDivider()

            // 2. Compact 3-step typography size bar (A- / 标准 / A+)
            HStack(spacing: 0) {
                Button {
                    update { store.readerFontScale = store.readerFontScale.steppedDown() }
                } label: {
                    Text("A-")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(store.readerFontScale.canStepDown ? palette.ink : palette.mutedInk.opacity(0.45))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!store.readerFontScale.canStepDown)
                .hoverEffect(.highlight)
                .accessibilityLabel("缩小字号")

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5, height: 18)

                Text(store.readerFontScale.displayName)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(minWidth: 68)
                    .multilineTextAlignment(.center)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5, height: 18)

                Button {
                    update { store.readerFontScale = store.readerFontScale.steppedUp() }
                } label: {
                    Text("A+")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundStyle(store.readerFontScale.canStepUp ? palette.ink : palette.mutedInk.opacity(0.45))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!store.readerFontScale.canStepUp)
                .hoverEffect(.highlight)
                .accessibilityLabel("增大字号")
            }
            .background(
                Capsule()
                    .fill(palette.linen)
            )
            .overlay(
                Capsule()
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
        }
        .padding(16)
        .frame(width: 248)
        .background(palette.elevatedSurface)
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance) -> some View {
        let isSelected = activeTheme.appearance == appearance
        let spec = swatchVisuals(for: appearance)

        return Button {
            update { store.readerAppearance = appearance }
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(spec.bg)
                        .frame(height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : spec.border,
                                    lineWidth: isSelected ? 2 : 0.75
                                )
                        )

                    VStack(spacing: 3) {
                        Text("λ")
                            .font(.system(size: 16, weight: .semibold, design: .serif))
                            .foregroundStyle(spec.fg)
                        Capsule()
                            .fill(spec.accent)
                            .frame(width: 14, height: 2.5)
                    }
                }

                Text(appearance.displayName)
                    .font(EditorialFonts.footnote)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("切换\(appearance.displayName)主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(for appearance: ReaderAppearance) -> (bg: Color, fg: Color, accent: Color, border: Color) {
        switch appearance {
        case .light, .system:
            return (Color(hex: 0xF7F6F2), Color(hex: 0x16171A), Color(hex: 0x2B4ACB), Color(hex: 0x16171A, alpha: 0.14))
        case .paper:
            return (Color(hex: 0xF4EFE6), Color(hex: 0x221D16), Color(hex: 0x3B53B0), Color(hex: 0x221D16, alpha: 0.16))
        case .dark:
            return (Color(hex: 0x111215), Color(hex: 0xF2F3F7), Color(hex: 0x7A9BFF), Color(hex: 0xF2F3F7, alpha: 0.18))
        }
    }

    private func update(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.quick) {
                action()
            }
        }
    }
}

// MARK: - Static Editorial Brand Mark (Zero Idle Animation)

public struct EditorialStaticBrandMark: View {
    @Environment(\.editorialPalette) private var palette

    public var size: CGFloat

    public init(size: CGFloat = 36) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(palette.accentTint)
            Text("λ")
                .font(.system(size: size * 0.56, weight: .semibold, design: .serif))
                .foregroundStyle(palette.accent)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    public let title: String

    public init(title: String) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        content
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(palette.sidebarBackground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 6 workspace sidebars.
    func studioSidebarStyle(title: String) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.footnote)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    accessory
                }
            }

            if let progress {
                let clamped = min(max(progress, 0.0), 1.0)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(0, proxy.size.width * clamped))
                    }
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.vertical, 2)
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView, Controls == EmptyView {
    init(subtitle: String? = nil, progress: Double? = nil) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Controls == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Filter option descriptor for `StudioSidebarFilterStrip`.
public struct StudioSidebarFilterOption: Identifiable, Hashable, Sendable {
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

/// Borderless Apple-native tonal filter chip.
public struct StudioSidebarFilterChip: View {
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
                        .opacity(isSelected ? 0.88 : 0.68)
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isSelected ? palette.accent : palette.linen)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips.
public struct StudioSidebarFilterStrip: View {
    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    StudioSidebarFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id
                    ) {
                        selection = option.id
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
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
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}

/// Unified native iPadOS sidebar row shared identically across all 6 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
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
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.codeInline)
                            .fontWeight(EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSelected ? .semibold : .medium,
                                bold: .bold
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.captionProse.weight(EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSelected ? .semibold : .medium,
                                bold: .bold
                            )),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 13.0,
                            lineSpacing: 1.5,
                            lineLimit: 2,
                            showCodeBackground: false
                        )
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: .caption,
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                    }
                }

                Spacer(minLength: 4)

                trailing
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension StudioSidebarRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact tabular monospace index badge for `StudioSidebarRow` (e.g., "01", "P1", "λ").
public struct StudioSidebarIndexBadge: View {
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
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state for sidebar search/filter misses.
public struct StudioSidebarEmptyState: View {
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
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

// MARK: - Cached Lightweight Haskell Syntax Highlighter (Xcode Light & Dark Inspired)

public enum HaskellSyntaxHighlighter {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var darkCache: [String: AttributedString] = [:]
        var lightCache: [String: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxEntries = 384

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
        // Swiss-Japanese Mathematical Atelier calibrated syntax palette (disciplined Indigo / Vermilion / Jade harmony)
        let baseColor = onDarkWell ? Color(hex: 0xECEEF4) : Color(hex: 0x16171A)
        let keywordColor = onDarkWell ? Color(hex: 0xF0785E) : Color(hex: 0xC6432B)
        let typeColor = onDarkWell ? Color(hex: 0x7A9BFF) : Color(hex: 0x2B4ACB)
        let stringColor = onDarkWell ? Color(hex: 0x47C49F) : Color(hex: 0x1D8A6B)
        let commentColor = onDarkWell ? Color(hex: 0x787F90) : Color(hex: 0x767A84)
        let numberColor = onDarkWell ? Color(hex: 0xB8A6FF) : Color(hex: 0x5245A8)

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

// MARK: - Editorial Badge (Soft Tonal Pill — No Boxy CSS Borders)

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
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(backgroundColor)
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.isHighContrast ? foregroundColor.opacity(0.55) : Color.clear, lineWidth: 1)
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
}

// MARK: - Delicate 0.5pt Apple Hairline Divider

public struct HairlineDivider: View {
    @Environment(\.editorialPalette) private var palette

    public var structural: Bool

    public init(structural: Bool = false) {
        self.structural = structural
    }

    public var body: some View {
        Rectangle()
            .fill(structural ? palette.structuralRule : palette.hairline)
            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.monoBadge)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.sectionHeading,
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
                    font: EditorialFonts.captionProse,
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
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String?
    public let code: String
    public let displayCode: String?
    public let description: String?
    public let expectedOutput: String?
    public let typeQuery: String?
    public let languageLabel: String
    public let codeFont: Font?

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell",
        codeFont: Font? = nil
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
        self.codeFont = codeFont
    }

    public init(snippet: CodeSnippet, codeFont: Font? = nil) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell",
            codeFont: codeFont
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
            ? HaskellSyntaxHighlighter.highlight(visibleCode, onDarkWell: palette.isDark)
            : AttributedString(visibleCode)

        VStack(alignment: .leading, spacing: 0) {
            // Quiet architectural title bar (shown only when a title or non-default language label adds meaning)
            if (title != nil && !(title?.isEmpty ?? true)) || !languageLabel.lowercased().contains("haskell") {
                HStack(spacing: 8) {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 3, height: 12)
                        .accessibilityHidden(true)

                    if let title, !title.isEmpty {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.footnote.weight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold)),
                            color: palette.secondaryInk,
                            codePointSize: 12,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                    } else {
                        Text(languageLabel)
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.codeMuted)
                    }

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.65))

                HairlineDivider()
            }

            // Horizontally scrollable code well (text remains selectable on long-press)
            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(codeFont ?? EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Optional expected output or concise description footer
            if (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true)) ||
                (description != nil && !(description?.isEmpty ?? true)) {
                HairlineDivider()

                VStack(alignment: .leading, spacing: 6) {
                    if let expectedOutput, !expectedOutput.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Text("输出")
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.jade)
                                .padding(.top, 2)
                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(expectedOutput)
                                    .font(EditorialFonts.codeCaption)
                                    .foregroundStyle(palette.codeInk.opacity(0.9))
                                    .textSelection(.enabled)
                            }
                        }
                    }

                    if let description, !description.isEmpty {
                        EditorialInlineText(
                            description,
                            font: EditorialFonts.footnote,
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
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }
}

// MARK: - Pitfall Callout View (Editorial 3pt Vermilion Rail — Zero Copy-Button Clutter)

public struct PitfallCalloutView: View {
    @Environment(\.editorialPalette) private var palette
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
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        "易错点 · \(title)",
                        font: EditorialFonts.cardTitle.weight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                EditorialInlineText(
                    bodyText,
                    font: EditorialFonts.bodyProse,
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
        .background(palette.vermilionTint)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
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
        let tint = isWrong ? palette.vermilionTint : palette.jadeTint

        return VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(EditorialFonts.codeCaption)
                .fontWeight(.semibold)
                .foregroundStyle(accent)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark))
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
        .draggable(code)
    }
}

// MARK: - Celebration Toast Banner (Native Liquid Glass / Material Pill)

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
        let content = HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.verified)
                .accessibilityHidden(true)

            Text(message)
                .font(EditorialFonts.captionProse)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                .foregroundStyle(palette.ink)
                .lineLimit(2)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("关闭提示")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)

        Group {
            if #available(iOS 26.0, *) {
                content
                    .glassEffect(.regular, in: Capsule())
            } else {
                content
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已完成：\(message)")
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
