import SwiftUI
import UIKit

// MARK: - Unified Studio Settings Control (Identical Across All 5 Modules)

/// Single unified Settings button (`设置`) shared across Reader, Reduction, Typeclass, Hackage & Patterns.
/// Styled as a crisp icon-only native toolbar action matching the top-left sidebar toggle
/// and Reader's sibling `涂鸦` (`pencil.tip`) button.
/// - When `usesRootOverlay == true` (Regular `RootShellView`), toggles `store.isAppearancePopoverPresented`
///   with zero `UIPopoverPresentationController` / `UIHostingController` instantiation overhead.
/// - When `usesRootOverlay == false` (Compact / standalone chapter window), presents a deterministically
///   sized `.popover` with explicit height and opaque `.presentationBackground(palette.elevatedSurface)`.
public struct StudioAppearanceButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var usesRootOverlay: Bool
    @State private var isLocalPopoverPresented: Bool = false

    public init(usesRootOverlay: Bool = false) {
        self.usesRootOverlay = usesRootOverlay
    }

    private var isActive: Bool {
        usesRootOverlay ? store.isAppearancePopoverPresented : isLocalPopoverPresented
    }

    private var localPopoverHeight: CGFloat {
        StudioAppearancePopover.fixedHeight(
            showsFocusToggle: store.activeMode == .reader && horizontalSizeClass == .regular
        )
    }

    public var body: some View {
        let triggerButton = Button {
            StudioHaptics.selection()
            if usesRootOverlay {
                let willPresent = !store.isAppearancePopoverPresented
                if willPresent {
                    dismissStudioKeyboard()
                }
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    store.isAppearancePopoverPresented = willPresent
                }
            } else {
                if !isLocalPopoverPresented {
                    dismissStudioKeyboard()
                }
                isLocalPopoverPresented.toggle()
            }
        } label: {
            Image(systemName: "gearshape")
                .font(.body.weight(.medium))
                .foregroundStyle(isActive ? palette.accent : palette.ink)
                .accessibilityHidden(true)
        }
        .hoverEffect(.highlight)
        .accessibilityLabel("设置")
        .accessibilityValue("\(palette.theme.displayName)，字号\(store.readerFontScale.displayName)")
        .accessibilityHint("切换柔白或墨夜外观、调节全局字号或开启专注阅读")

        if usesRootOverlay {
            triggerButton
        } else {
            triggerButton
                .popover(isPresented: $isLocalPopoverPresented, arrowEdge: .top) {
                    StudioAppearancePopover()
                        .frame(width: StudioAppearancePopover.fixedWidth, height: localPopoverHeight)
                        .environment(store)
                        .environment(\.editorialPalette, palette)
                        .environment(\.studioFontScale, store.readerFontScale)
                        .environment(\.horizontalSizeClass, horizontalSizeClass)
                        .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                        .presentationBackground(palette.elevatedSurface)
                        .presentationCompactAdaptation(.popover)
                }
                .onAppear {
                    if store.debugShowAppearancePopover {
                        store.debugShowAppearancePopover = false
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            isLocalPopoverPresented = true
                        }
                    }
                }
                .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
                    if shouldShow {
                        store.debugShowAppearancePopover = false
                        isLocalPopoverPresented = true
                    }
                }
        }
    }
}

/// Pure-GPU `Animatable` equal-width sliding thumb for `StudioAppearancePopover`'s 3-step font bar
/// (`A-` | `标准` | `A+`). Uses a single GPU offset tween with zero `matchedGeometryEffect`.
private struct StudioFontScaleSlidingThumb: View, Animatable {
    var normalizedIndex: CGFloat
    let slotCount: Int
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool

    var animatableData: CGFloat {
        get { normalizedIndex }
        set { normalizedIndex = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let totalSpacing = spacing * CGFloat(max(slotCount - 1, 0))
            let slotWidth = max((proxy.size.width - totalSpacing) / CGFloat(max(slotCount, 1)), 20)
            let xOffset = normalizedIndex * (slotWidth + spacing)

            Capsule(style: .continuous)
                .fill(fillColor)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isHighContrast ? 1.0 : 0.5)
                )
                .shadow(
                    color: Color.black.opacity(isDark ? 0.24 : 0.06),
                    radius: 2.5,
                    x: 0,
                    y: 1
                )
                .frame(width: slotWidth, height: proxy.size.height)
                .offset(x: xOffset)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lightweight opacity-only tactile press style for appearance popover controls so
/// button presses never fight window-snapshot cross-dissolves.
private struct StudioPopoverControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1.0)
    }
}

/// Minimal, cohesive Apple Books-grade Settings card (`设置`):
///   1. Two sculpted studio surface swatches (`柔白` | `墨夜`) paired with a non-blocking 220ms
///      GPU IOSurface snapshot cross-dissolve around a single atomic root commit.
///   2. Compact 3-step global font-scale bar (`A-` | `标准` | `A+`) with a pure-GPU `Animatable`
///      sliding pill paired with a 180ms GPU IOSurface snapshot cross-dissolve.
///   3. Native `专注阅读` toggle shown exclusively in Reader mode on Regular width.
public struct StudioAppearancePopover: View {
    public static let fixedWidth: CGFloat = 268

    public static func fixedHeight(showsFocusToggle: Bool) -> CGFloat {
        showsFocusToggle ? 252 : 190
    }

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public var usesCardChrome: Bool

    public init(usesCardChrome: Bool = false) {
        self.usesCardChrome = usesCardChrome
    }

    private var focusReadingBinding: Binding<Bool> {
        Binding(
            get: { store.isFocusReadingMode },
            set: { newValue in
                guard store.isFocusReadingMode != newValue else { return }
                StudioHaptics.selection()
                store.isFocusReadingMode = newValue
            }
        )
    }

    private static func scaleIndex(for scale: ReaderFontScale) -> CGFloat {
        switch scale {
        case .compact: return 0
        case .standard: return 1
        case .large: return 2
        }
    }

    public var body: some View {
        let currentAppearance = store.readerAppearance
        let currentFontScale = store.readerFontScale
        let thumbFill = palette.segmentedThumb
        let thumbBorder = palette.segmentedThumbBorder

        VStack(alignment: .leading, spacing: 14) {
            // 1. Two calm sculpted studio swatches (柔白 | 墨夜) — self-explanatory visual surfaces
            HStack(spacing: 12) {
                ForEach(ReaderAppearance.studioSwatches) { swatch in
                    surfaceSwatchButton(swatch, isSelected: currentAppearance == swatch)
                }
            }

            HairlineDivider()

            // 2. Direct 3-option global font-scale bar (A- | 标准 | A+) with pure-GPU Animatable sliding thumb
            ZStack {
                StudioFontScaleSlidingThumb(
                    normalizedIndex: Self.scaleIndex(for: currentFontScale),
                    slotCount: 3,
                    fillColor: thumbFill,
                    borderColor: thumbBorder,
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast
                )
                .transaction(value: currentFontScale) { tx in
                    if reduceMotion {
                        tx.animation = nil
                    } else {
                        tx.disablesAnimations = false
                        tx.animation = .spring(response: 0.26, dampingFraction: 0.84)
                    }
                }

                HStack(spacing: 3) {
                    fontScaleSegmentButton(
                        title: "A-",
                        targetScale: .compact,
                        isSelected: currentFontScale == .compact,
                        fontSize: 14,
                        fontDesign: .serif,
                        accessibilityHintText: "切换为紧凑小字号"
                    )

                    fontScaleSegmentButton(
                        title: "标准",
                        targetScale: .standard,
                        isSelected: currentFontScale == .standard,
                        fontSize: 13.5,
                        fontDesign: .default,
                        accessibilityHintText: "切换为标准字号"
                    )

                    fontScaleSegmentButton(
                        title: "A+",
                        targetScale: .large,
                        isSelected: currentFontScale == .large,
                        fontSize: 16.5,
                        fontDesign: .serif,
                        accessibilityHintText: "切换为舒适大字号"
                    )
                }
            }
            .frame(height: EditorialMetrics.minTapTarget - 6)
            .padding(3)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    .allowsHitTesting(false)
            )

            // 3. 专注阅读 (visible exclusively in 精读 Reader mode on Regular width where a persistent sidebar exists)
            if store.activeMode == .reader && horizontalSizeClass == .regular {
                HairlineDivider()

                Toggle(isOn: focusReadingBinding) {
                    Text("专注阅读")
                        .font(.subheadline)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
                .tint(palette.accent)
                .accessibilityLabel("专注阅读，隐藏侧栏")
            }
        }
        .padding(16)
        .frame(width: Self.fixedWidth)
        .background {
            if usesCardChrome {
                // Opaque rounded-rect fill + shape-attached shadow: zero `.clipShape` offscreen mask
                // and zero composite-tree shadow rasterization on A10X PowerVR GPU.
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.elevatedSurface)
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.34 : 0.11),
                        radius: 8,
                        x: 0,
                        y: 4
                    )
            } else {
                palette.elevatedSurface
            }
        }
        .overlay {
            if usesCardChrome {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.6
                    )
                    .allowsHitTesting(false)
            }
        }
        .studioTopHighlight(
            cornerRadius: StudioRadius.md,
            palette: usesCardChrome ? palette : .light
        )
    }

    private func fontScaleSegmentButton(
        title: String,
        targetScale: ReaderFontScale,
        isSelected: Bool,
        fontSize: CGFloat,
        fontDesign: Font.Design,
        accessibilityHintText: String
    ) -> some View {
        Button {
            guard store.readerFontScale != targetScale else { return }
            StudioHaptics.selection()
            StudioWindowTransition.crossDissolve(duration: 0.18, reduceMotion: reduceMotion) {
                store.readerFontScale = targetScale
            }
        } label: {
            Text(title)
                .font(.system(size: fontSize, weight: isSelected ? .semibold : .medium, design: fontDesign))
                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance, isSelected: Bool) -> some View {
        let spec = swatchVisuals(for: appearance)

        return Button {
            guard store.readerAppearance != appearance else { return }
            StudioHaptics.selection()
            // Single-pass commit: let SwiftUI's `.preferredColorScheme` flip UIKit traits in the same
            // CA::Transaction::commit() (avoiding synchronous `keyWindow.overrideUserInterfaceStyle`
            // double-layout passes that stall A10X by 500ms+).
            StudioWindowTransition.crossDissolve(duration: 0.22, reduceMotion: reduceMotion) {
                store.readerAppearance = appearance
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(spec.bg)
                            .frame(height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : spec.border,
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )

                        VStack(spacing: 4) {
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(spec.fg)
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(spec.accent)
                                    .frame(width: 14, height: 2.5)
                                Capsule()
                                    .fill(spec.fg.opacity(0.28))
                                    .frame(width: 10, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(spec.bg).padding(1))
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    Image(systemName: appearance.iconName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(appearance.displayName)
                        .font(EditorialFonts.footnote)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(appearance.displayName)
        .accessibilityHint("切换\(appearance.displayName)外观主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(for appearance: ReaderAppearance) -> (bg: Color, fg: Color, accent: Color, border: Color) {
        let swatchPalette = EditorialPalette.forTheme(appearance.theme)
        return (swatchPalette.canvas, swatchPalette.ink, swatchPalette.accent, swatchPalette.structuralRule)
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
