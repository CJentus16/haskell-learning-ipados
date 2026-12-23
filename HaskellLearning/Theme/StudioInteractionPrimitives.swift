import SwiftUI
import UIKit

// MARK: - Wave 29 Unified Signature Bookmark System (`精读` & `Hackage`)

/// Shared bookmark choreography tokens (`scale 1.28→0.90→1.05→1.0`, `rotation -8°→+4°→0°`, 0.30s).
public enum StudioBookmarkMotion {
    public static let duration: Double = 0.30
    public static let peakScale: CGFloat = 1.28
    public static let squashScale: CGFloat = 0.90
    public static let settleScale: CGFloat = 1.05
    public static let leftTiltDegrees: Double = -8.0
    public static let rightTiltDegrees: Double = 4.0
    public static let stateSpring: Animation = .spring(response: 0.28, dampingFraction: 0.80)
}

private struct StudioBookmarkPopKeyframe {
    var scale: CGFloat = 1.0
    var rotationDegrees: Double = 0.0
}

private struct StudioBookmarkPopModifier: ViewModifier {
    let trigger: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(
            initialValue: StudioBookmarkPopKeyframe(),
            trigger: reduceMotion ? 0 : trigger
        ) { view, frame in
            view
                .scaleEffect(frame.scale)
                .rotationEffect(.degrees(frame.rotationDegrees))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(StudioBookmarkMotion.peakScale, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.squashScale, duration: 0.08)
                CubicKeyframe(StudioBookmarkMotion.settleScale, duration: 0.07)
                CubicKeyframe(1.0, duration: 0.06)
            }
            KeyframeTrack(\.rotationDegrees) {
                CubicKeyframe(StudioBookmarkMotion.leftTiltDegrees, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.rightTiltDegrees, duration: 0.08)
                CubicKeyframe(0.0, duration: 0.13)
            }
        }
    }
}

public extension View {
    /// Applies the unified 4-keyframe pure-GPU bookmark pop + tilt (`0.30s`) whenever `trigger` increments.
    func studioBookmarkPop(trigger: Int, reduceMotion: Bool = false) -> some View {
        modifier(StudioBookmarkPopModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

/// Unified bookmark HUD helper guaranteeing `.vermilion` tone, `bookmark.fill` on add, and `bookmark.slash` on remove.
@MainActor
public enum StudioBookmarkFeedback {
    public static func showHud(
        store: AppStateStore,
        isBookmarked: Bool,
        addedMessage: String = "已加入收藏",
        removedMessage: String = "已取消收藏",
        badge: String? = nil
    ) {
        store.showHud(
            icon: isBookmarked ? "bookmark.fill" : "bookmark.slash",
            message: isBookmarked ? addedMessage : removedMessage,
            badge: badge,
            tone: .vermilion
        )
    }
}

/// Shared vermilion bookmark glyph with pure-GPU 4-keyframe pop+tilt on `false → true` (for Reader & Hackage sidebar rows).
public struct StudioBookmarkGlyph: View {
    @Environment(\.editorialPalette) private var palette

    public let isBookmarked: Bool
    public var size: CGFloat
    public var reduceMotion: Bool
    public var showWhenUnbookmarked: Bool
    public var bounceTrigger: Int

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool = true,
        size: CGFloat = 11,
        reduceMotion: Bool = false,
        showWhenUnbookmarked: Bool = false,
        bounceTrigger: Int = 0
    ) {
        self.isBookmarked = isBookmarked
        self.size = size
        self.reduceMotion = reduceMotion
        self.showWhenUnbookmarked = showWhenUnbookmarked
        self.bounceTrigger = bounceTrigger
    }

    public var body: some View {
        if isBookmarked || showWhenUnbookmarked {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffectsRemoved(reduceMotion)
                .studioBookmarkPop(trigger: popNonce &+ bounceTrigger, reduceMotion: reduceMotion)
                .onChange(of: isBookmarked) { oldValue, newValue in
                    if !oldValue && newValue {
                        popNonce &+= 1
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

/// Presentation style for `StudioBookmarkButton`.
public enum StudioBookmarkButtonStyle: Equatable, Sendable {
    /// `36×36pt` circle inside a `44×44pt` HIG hit target (Hackage detail headers).
    case circle
    /// Compact capsule pill with label (Reader folio popover).
    case pill(title: String)
}

/// Unified vermilion bookmark button with 4-keyframe pop+tilt on `false → true`, `.symbolEffect(.replace)`,
/// and built-in `StudioHaptics.tap()`.
public struct StudioBookmarkButton: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let isBookmarked: Bool
    public let style: StudioBookmarkButtonStyle
    public var accessibilityItemName: String?
    public var reduceMotion: Bool?
    public let action: () -> Void

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool,
        style: StudioBookmarkButtonStyle = .circle,
        accessibilityItemName: String? = nil,
        reduceMotion: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.isBookmarked = isBookmarked
        self.style = style
        self.accessibilityItemName = accessibilityItemName
        self.reduceMotion = reduceMotion
        self.action = action
    }

    private var resolvedAccessibilityLabel: String {
        if let name = accessibilityItemName, !name.isEmpty {
            return isBookmarked ? "取消收藏 \(name)" : "收藏 \(name)"
        }
        switch style {
        case .circle:
            return isBookmarked ? "取消收藏" : "收藏"
        case .pill(let title):
            return title
        }
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let toggleSpring: Animation? = effectiveReduceMotion ? nil : StudioBookmarkMotion.stateSpring
        let activeBorder = palette.vermilion.opacity(palette.isHighContrast ? 0.72 : 0.34)

        Button {
            StudioHaptics.tap()
            action()
        } label: {
            switch style {
            case .circle:
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(effectiveReduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Circle())

            case .pill(let title):
                HStack(spacing: 6) {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(effectiveReduceMotion)
                        .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)

                    Text(title)
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(minHeight: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                        .animation(toggleSpring, value: isBookmarked)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                        .animation(toggleSpring, value: isBookmarked)
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: style == .circle ? 0.92 : 0.96,
                pressedOpacity: style == .circle ? 0.86 : 0.88
            )
        )
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(resolvedAccessibilityLabel)
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

// MARK: - Wave 29 Unified Reset, Disclosure Chip, Cross-Link Pill & Share Sheet Primitives

/// Unified reset button across all 5 workspaces (`EditorialOutlineButtonStyle(compact: true)`,
/// `.symbolEffect(.bounce)`, unified `0.42` disabled opacity, and `StudioHaptics.tap()`).
public struct StudioResetButton: View {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String?
    public let isDisabled: Bool
    public let reduceMotion: Bool
    public var tint: Color?
    public var accessibilityLabelText: String?
    public let action: () -> Void

    @State private var bounceNonce: Int = 0

    public init(
        title: String? = nil,
        isDisabled: Bool = false,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        accessibilityLabel: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isDisabled = isDisabled
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.accessibilityLabelText = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        Button {
            StudioHaptics.tap()
            bounceNonce &+= 1
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolEffect(.bounce, value: bounceNonce)
                    .symbolEffectsRemoved(effectiveReduceMotion)

                if let title, !title.isEmpty {
                    Text(title)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
        .accessibilityLabel(accessibilityLabelText ?? ((title?.isEmpty == false) ? title! : "重置"))
    }
}

/// Unified Capsule disclosure chip (`minHeight: 44`, `StudioLiteTactileButtonStyle`,
/// rotating `EditorialDisclosureChevron`, and `StudioHaptics.selection()`).
public struct StudioDisclosureChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String
    public var expandedTitle: String?
    public var systemImage: String?
    @Binding public var isExpanded: Bool
    public var tint: Color?
    public var reduceMotion: Bool?
    public var onToggle: ((Bool) -> Void)?

    public init(
        title: String,
        expandedTitle: String? = nil,
        systemImage: String? = nil,
        isExpanded: Binding<Bool>,
        tint: Color? = nil,
        reduceMotion: Bool? = nil,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self.title = title
        self.expandedTitle = expandedTitle
        self.systemImage = systemImage
        self._isExpanded = isExpanded
        self.tint = tint
        self.reduceMotion = reduceMotion
        self.onToggle = onToggle
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let activeTint = tint ?? palette.accent
        let fg = isExpanded ? activeTint : (tint ?? palette.secondaryInk)
        let fillColor = isExpanded
            ? activeTint.opacity(palette.isDark ? 0.16 : 0.10)
            : palette.folio
        let borderColor = isExpanded
            ? activeTint.opacity(palette.isHighContrast ? 0.68 : 0.30)
            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)
        let displayTitle = (isExpanded ? expandedTitle : nil) ?? title

        Button {
            StudioHaptics.selection()
            if effectiveReduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(EditorialMotion.disclosure) {
                    isExpanded.toggle()
                }
            }
            onToggle?(isExpanded)
        } label: {
            HStack(spacing: 6) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(displayTitle)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)

                EditorialDisclosureChevron(isExpanded: isExpanded, tint: fg)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(
                Capsule(style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: 0.96,
                pressedOpacity: 0.88
            )
        )
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}

/// Destination workspace category for `StudioCrossLinkPill`.
public enum StudioCrossLinkDestination: String, CaseIterable, Equatable, Hashable, Sendable {
    case chapter
    case hackage
    case typeclass
    case reduction
    case playground
    case pattern

    public var systemImage: String {
        switch self {
        case .chapter: return "book.closed"
        case .hackage: return "books.vertical"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .reduction: return "arrow.triangle.branch"
        case .playground: return "slider.horizontal.3"
        case .pattern: return "square.stack.3d.up"
        }
    }
}

/// Visual hierarchy level for `StudioCrossLinkPill`.
public enum StudioCrossLinkProminence: String, Equatable, Hashable, Sendable {
    case primary
    case secondary
    case subtle
}

/// Unified cross-module navigation pill (leading destination glyph, consistent trailing `arrow.up.right`,
/// guaranteed `44pt` HIG hit target, and built-in `StudioHaptics.tap()`).
public struct StudioCrossLinkPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let destination: StudioCrossLinkDestination
    public let title: String
    public let prominence: StudioCrossLinkProminence
    public let reduceMotion: Bool
    public var tint: Color?
    public let action: () -> Void

    public init(
        destination: StudioCrossLinkDestination,
        title: String,
        prominence: StudioCrossLinkProminence = .secondary,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.destination = destination
        self.title = title
        self.prominence = prominence
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        switch prominence {
        case .primary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.90)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

        case .secondary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.72)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))

        case .subtle:
            let fg = tint ?? palette.secondaryInk
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.68)
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint?.opacity(0.11) ?? palette.folio)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(
                StudioLiteTactileButtonStyle(
                    reduceMotion: effectiveReduceMotion,
                    pressedScale: 0.96,
                    pressedOpacity: 0.88
                )
            )
            .hoverEffect(.highlight)
        }
    }

    private func pillLabel(arrowOpacity: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: destination.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: prominence == .primary ? .semibold : .medium, scale: fontScale))
                .lineLimit(1)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .semibold))
                .opacity(arrowOpacity)
                .accessibilityHidden(true)
        }
    }
}

/// Unified UIKit `UIActivityViewController` wrapper replacing feature-local `ActivityShareSheet` and `StudioWAVShareSheet`.
public struct StudioActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]
    public var excludedActivityTypes: [UIActivity.ActivityType]?

    public init(
        items: [Any],
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = items
        self.excludedActivityTypes = excludedActivityTypes
    }

    public init(
        url: URL,
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = [url]
        self.excludedActivityTypes = excludedActivityTypes
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = excludedActivityTypes
        return controller
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
