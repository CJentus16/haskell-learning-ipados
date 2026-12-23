import QuartzCore
import SwiftUI
import UIKit

// MARK: - Calibrated Apple Design Award Motion Language (Reduce-Motion Aware)

public enum EditorialMotion {
    /// Tactile spring compression for buttons, chips, swatches, and sidebar rows.
    public static let tactilePress: Animation = .spring(response: 0.24, dampingFraction: 0.72)

    /// Fluid gliding spring for pure-GPU segmented thumbs, mode capsules, and filter strips.
    public static let segmentedGlide: Animation = .spring(response: 0.34, dampingFraction: 0.82)

    /// Silky weighted spring choreography for collapsible disclosures, hints, and media drawers.
    public static let disclosure: Animation = .spring(response: 0.40, dampingFraction: 0.86)

    /// Weighted physical 3D book-flip spring for matte concept flashcards.
    public static let cardFlip: Animation = .spring(response: 0.54, dampingFraction: 0.82)

    /// Physical deck promotion spring as peeking cards rise and settle into the top slot.
    public static let deckPromote: Animation = .spring(response: 0.42, dampingFraction: 0.80)

    /// Cohesive morph spring for workspace crossfades, inspector specimen swaps, and swatch selections.
    public static let heroMorph: Animation = .spring(response: 0.38, dampingFraction: 0.84)

    /// Lively spring tuned for Raycast-style bottom HUD toasts.
    public static let hudPop: Animation = .spring(response: 0.36, dampingFraction: 0.78)

    /// Crisp spring for selection highlights, tabs, chips, and step transitions.
    public static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Fluid editorial spring for panels, cards, and graph focus transitions.
    public static let smooth: Animation = heroMorph

    /// Backwards-compatible alias for `cardFlip`.
    public static let flip: Animation = cardFlip

    /// Subtle fast ease for micro-opacity transitions.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Backwards-compatible alias for `hudPop`.
    public static let hud: Animation = hudPop

    /// Gentle horizontal spring curve paired with `EditorialShakeEffect`.
    public static let gentleShake: Animation = .spring(response: 0.34, dampingFraction: 0.42)

    /// Returns `animation` unless Reduce Motion is enabled.
    public static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Executes `body` inside `withAnimation(animation)` unless Reduce Motion is enabled.
    public static func perform(_ animation: Animation, reduceMotion: Bool, _ body: () -> Void) {
        if reduceMotion {
            body()
        } else {
            withAnimation(animation, body)
        }
    }
}

// MARK: - Non-Blocking GPU IOSurface Snapshot Cross-Dissolve (120Hz A10X-Grade Theme & Font Switch)

/// Captures the currently presented GPU IOSurface in `< 1ms` (`snapshotView(afterScreenUpdates: false)`),
/// commits UIKit `overrideUserInterfaceStyle` + SwiftUI state atomically behind the opaque snapshot,
/// and after `CA::Transaction::commit()` lands on the next display frame, fades ONLY `snapshot.alpha`
/// `1 -> 0` on the GPU with zero SwiftUI diffing per frame and zero blocking offscreen window rasterization.
@MainActor
public enum StudioWindowTransition {
    private final class NextFrameTrigger: NSObject {
        private var displayLink: CADisplayLink?
        private var callback: (() -> Void)?

        func schedule(_ block: @escaping () -> Void) {
            cancel()
            callback = block
            let link = CADisplayLink(target: self, selector: #selector(handleTick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func cancel() {
            displayLink?.invalidate()
            displayLink = nil
            callback = nil
        }

        @objc private func handleTick() {
            let block = callback
            cancel()
            block?()
        }
    }

    private final class RevealGate {
        var didStart: Bool = false
    }

    private static weak var activeOverlay: UIView?
    private static var activeTrigger: NextFrameTrigger?
    private static var activeBarrierTimeoutTask: Task<Void, Never>?
    private static var transitionGeneration: UInt64 = 0

    public static func crossDissolve(
        duration: TimeInterval,
        reduceMotion: Bool,
        overrideUserInterfaceStyle: UIUserInterfaceStyle? = nil,
        prepareBeforeReveal: (@MainActor (@escaping @MainActor () -> Void) -> Void)? = nil,
        commit: @escaping @MainActor () -> Void
    ) {
        transitionGeneration &+= 1
        let generation = transitionGeneration

        activeTrigger?.cancel()
        activeTrigger = nil
        activeBarrierTimeoutTask?.cancel()
        activeBarrierTimeoutTask = nil

        let commitAtomically: @MainActor (UIWindow?) -> Void = { window in
            UIView.performWithoutAnimation {
                if let style = overrideUserInterfaceStyle, let window {
                    window.overrideUserInterfaceStyle = style
                }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    commit()
                }
            }
        }

        let foregroundWindows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }

        guard let keyWindow = foregroundWindows.first(where: \.isKeyWindow) ?? foregroundWindows.first else {
            commitAtomically(nil)
            return
        }

        guard !reduceMotion, duration > 0 else {
            if let previous = activeOverlay {
                previous.layer.removeAllAnimations()
                previous.removeFromSuperview()
                activeOverlay = nil
            }
            commitAtomically(keyWindow)
            return
        }

        // Capture the already-composited GPU IOSurface (< 1ms) BEFORE detaching any in-flight overlay
        // so rapid double-taps blend smoothly from the current visible state with zero pop.
        let snapshot = keyWindow.snapshotView(afterScreenUpdates: false)

        if let previous = activeOverlay {
            previous.layer.removeAllAnimations()
            previous.removeFromSuperview()
            activeOverlay = nil
        }

        guard let snapshot else {
            commitAtomically(keyWindow)
            return
        }

        snapshot.frame = keyWindow.bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        snapshot.isUserInteractionEnabled = false
        snapshot.accessibilityElementsHidden = true
        keyWindow.addSubview(snapshot)
        activeOverlay = snapshot

        commitAtomically(keyWindow)

        let trigger = NextFrameTrigger()
        activeTrigger = trigger
        trigger.schedule {
            MainActor.assumeIsolated {
                guard transitionGeneration == generation, snapshot.superview != nil else {
                    snapshot.removeFromSuperview()
                    if activeOverlay === snapshot { activeOverlay = nil }
                    return
                }
                activeTrigger = nil

                let revealGate = RevealGate()
                let startReveal: @MainActor () -> Void = {
                    guard !revealGate.didStart else { return }
                    revealGate.didStart = true
                    activeBarrierTimeoutTask?.cancel()
                    activeBarrierTimeoutTask = nil

                    guard transitionGeneration == generation, snapshot.superview != nil else {
                        snapshot.removeFromSuperview()
                        if activeOverlay === snapshot { activeOverlay = nil }
                        return
                    }

                    UIView.animate(
                        withDuration: duration,
                        delay: 0,
                        options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
                    ) {
                        snapshot.alpha = 0.0
                    } completion: { _ in
                        snapshot.removeFromSuperview()
                        if activeOverlay === snapshot {
                            activeOverlay = nil
                        }
                    }
                }

                if let prepareBeforeReveal {
                    // Safety ceiling (160ms): guarantees the opaque window snapshot can never hang
                    // while waiting for an async GPU texture commit (e.g. Typeclass dual-theme miss).
                    activeBarrierTimeoutTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 160_000_000)
                        guard !Task.isCancelled else { return }
                        startReveal()
                    }
                    prepareBeforeReveal {
                        startReveal()
                    }
                } else {
                    startReveal()
                }
            }
        }
    }
}

// MARK: - Curated Monograph Typography (Dynamic Type Semantic Fonts)

public enum EditorialFonts {
    /// Sculptural oversized numeral for monograph chapter openers & pattern indices.
    public static let monographNumeral: Font = .system(size: 72, weight: .light, design: .serif).monospacedDigit()

    /// Chapter opener display title — scales with Dynamic Type `.largeTitle`.
    public static let displayTitle: Font = .system(.largeTitle, design: .serif).weight(.semibold)

    /// Primary page title — scales with Dynamic Type `.title`.
    public static let chapterTitle: Font = .system(.title, design: .serif).weight(.semibold)

    /// Section heading — scales with Dynamic Type `.title2`.
    public static let sectionHeading: Font = .system(.title2, design: .serif).weight(.semibold)

    /// Secondary heading / breakout plate title — scales with Dynamic Type `.title3`.
    public static let subheading: Font = .system(.title3, design: .default).weight(.semibold)

    /// Editorial card or callout title — scales with Dynamic Type `.headline`.
    public static let cardTitle: Font = .system(.headline, design: .default)

    /// Lead paragraph / epigraph — scales with Dynamic Type `.title3`.
    public static let leadProse: Font = .system(.title3, design: .default)

    /// Primary body prose — scales with Dynamic Type `.body`.
    public static let bodyProse: Font = .system(.body, design: .default)

    /// Supporting annotations and captions — scales with Dynamic Type `.subheadline`.
    public static let captionProse: Font = .system(.subheadline, design: .default)

    /// Metadata and footnotes — scales with Dynamic Type `.footnote`.
    public static let footnote: Font = .system(.footnote, design: .default)

    /// Code plates and blocks — scales with Dynamic Type `.callout`.
    public static let codeBody: Font = .system(.callout, design: .monospaced)

    /// Inline signatures and derivation expressions — scales with Dynamic Type `.subheadline`.
    public static let codeInline: Font = .system(.subheadline, design: .monospaced)

    /// Small monospace labels and tags — scales with Dynamic Type `.caption`.
    public static let codeCaption: Font = .system(.caption, design: .monospaced)

    /// Tabular monospace numerals for chapter numbers and step indices.
    public static let monoNumeral: Font = .system(.caption, design: .monospaced).monospacedDigit()

    /// Compact monospace pill badge.
    public static let monoBadge: Font = .system(.caption2, design: .monospaced).weight(.medium)

    // MARK: Precomputed Per-Scale Lookup Tables (Zero 18-Branch Scans or Runtime Font Construction)

    private struct ScaledFontTable: Sendable {
        let displayTitle: Font
        let titleSerif: Font
        let headingSerif: Font
        let subheadDefault: Font
        let cardTitle: Font
        let lead: Font
        let body: Font
        let caption: Font
        let footnote: Font
        let codeBody: Font
        let codeInline: Font
        let codeCaption: Font
        let readerTitleSerif: Font
        let readerTitleDefault: Font
        let readerHeadingSerif: Font
        let readerHeadingDefault: Font
        let readerLeadSerif: Font
        let readerLeadDefault: Font
        let readerBodySerif: Font
        let readerBodyDefault: Font
        let readerCode: Font
        let lookup: [Font: Font]

        init(scale: ReaderFontScale) {
            let dt = EditorialFonts.scaled(32, weight: .semibold, design: .serif, scale: scale)
            let ts = EditorialFonts.scaled(28, weight: .semibold, design: .serif, scale: scale)
            let hs = EditorialFonts.scaled(22, weight: .semibold, design: .serif, scale: scale)
            let sd = EditorialFonts.scaled(18.5, weight: .semibold, design: .default, scale: scale)
            let ct = EditorialFonts.scaled(16.5, weight: .semibold, design: .default, scale: scale)
            let ld = EditorialFonts.scaled(18.5, weight: .regular, design: .default, scale: scale)
            let bd = EditorialFonts.scaled(16.5, weight: .regular, design: .default, scale: scale)
            let cp = EditorialFonts.scaled(14.5, weight: .regular, design: .default, scale: scale)
            let fn = EditorialFonts.scaled(13, weight: .regular, design: .default, scale: scale)
            let cb = EditorialFonts.scaledCode(14.5, weight: .regular, scale: scale)
            let ci = EditorialFonts.scaledCode(14, weight: .regular, scale: scale)
            let cc = EditorialFonts.scaledCode(12.5, weight: .regular, scale: scale)
            let c12 = EditorialFonts.scaled(12, weight: .regular, design: .default, scale: scale)
            let c11 = EditorialFonts.scaled(11, weight: .regular, design: .default, scale: scale)

            self.displayTitle = dt
            self.titleSerif = ts
            self.headingSerif = hs
            self.subheadDefault = sd
            self.cardTitle = ct
            self.lead = ld
            self.body = bd
            self.caption = cp
            self.footnote = fn
            self.codeBody = cb
            self.codeInline = ci
            self.codeCaption = cc

            self.readerTitleSerif = .system(size: round(34 * scale.scaleFactor), weight: .semibold, design: .serif)
            self.readerTitleDefault = .system(size: round(34 * scale.scaleFactor), weight: .semibold, design: .default)
            self.readerHeadingSerif = .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: .serif)
            self.readerHeadingDefault = .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: .default)
            self.readerLeadSerif = .system(size: round(18.5 * scale.scaleFactor), weight: .regular, design: .serif)
            self.readerLeadDefault = .system(size: round(18.5 * scale.scaleFactor), weight: .regular, design: .default)
            self.readerBodySerif = .system(size: scale.bodyPointSize, weight: .regular, design: .serif)
            self.readerBodyDefault = .system(size: scale.bodyPointSize, weight: .regular, design: .default)
            self.readerCode = .system(size: scale.codePointSize, weight: .regular, design: .monospaced)

            self.lookup = [
                EditorialFonts.displayTitle: dt,
                EditorialFonts.chapterTitle: ts,
                EditorialFonts.sectionHeading: hs,
                EditorialFonts.subheading: sd,
                EditorialFonts.cardTitle: ct,
                EditorialFonts.leadProse: ld,
                EditorialFonts.bodyProse: bd,
                Font.body: bd,
                EditorialFonts.captionProse: cp,
                Font.subheadline: cp,
                EditorialFonts.footnote: fn,
                Font.footnote: fn,
                Font.headline: ct,
                Font.title3: sd,
                Font.title2: hs,
                Font.title: ts,
                Font.caption: c12,
                Font.caption2: c11,
                EditorialFonts.codeBody: cb,
                EditorialFonts.codeInline: ci,
                EditorialFonts.codeCaption: cc
            ]
        }
    }

    private static let compactTable = ScaledFontTable(scale: .compact)
    private static let standardTable = ScaledFontTable(scale: .standard)
    private static let largeTable = ScaledFontTable(scale: .large)

    private static func table(for scale: ReaderFontScale) -> ScaledFontTable {
        switch scale {
        case .compact: return compactTable
        case .standard: return standardTable
        case .large: return largeTable
        }
    }

    // MARK: Global Scaled Studio Typography Helpers

    public static func scaled(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledPoints(baseSize), weight: weight, design: design)
    }

    public static func scaled(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: ReaderFontScale,
        dynamicTypeSize: DynamicTypeSize
    ) -> Font {
        .system(size: scale.scaledPoints(baseSize, dynamicTypeSize: dynamicTypeSize), weight: weight, design: design)
    }

    public static func scaledCode(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledCodePoints(baseSize), weight: weight, design: .monospaced)
    }

    public static func scaledCode(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        scale: ReaderFontScale,
        dynamicTypeSize: DynamicTypeSize
    ) -> Font {
        .system(size: scale.scaledCodePoints(baseSize, dynamicTypeSize: dynamicTypeSize), weight: weight, design: .monospaced)
    }

    /// Clamped `UIFontMetrics` scale factor for UIKit views respecting Accessibility Dynamic Type.
    public static func uiFontMetricMultiplier(
        for traitCollection: UITraitCollection? = nil,
        maxMultiplier: CGFloat = 1.36
    ) -> CGFloat {
        let category = traitCollection?.preferredContentSizeCategory ?? .large
        return ReaderFontScale.dynamicTypeMultiplier(for: category, maxMultiplier: maxMultiplier)
    }

    public static func scaledTitle(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        design == .serif ? table(for: scale).titleSerif : scaled(28, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledHeading(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        design == .serif ? table(for: scale).headingSerif : scaled(22, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledSubhead(_ scale: ReaderFontScale, design: Font.Design = .default) -> Font {
        design == .default ? table(for: scale).subheadDefault : scaled(18.5, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledCardTitle(_ scale: ReaderFontScale) -> Font {
        table(for: scale).cardTitle
    }

    public static func scaledLead(_ scale: ReaderFontScale) -> Font {
        table(for: scale).lead
    }

    public static func scaledBody(_ scale: ReaderFontScale) -> Font {
        table(for: scale).body
    }

    public static func scaledCaption(_ scale: ReaderFontScale) -> Font {
        table(for: scale).caption
    }

    public static func scaledFootnote(_ scale: ReaderFontScale) -> Font {
        table(for: scale).footnote
    }

    public static func scaledCodeBody(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeBody
    }

    public static func scaledCodeInline(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeInline
    }

    public static func scaledCodeCaption(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeCaption
    }

    /// O(1) lookup mapping standard static `EditorialFonts` / SwiftUI text-style tokens to their
    /// precomputed `studioFontScale`-aware equivalents while leaving already-scaled custom fonts untouched.
    public static func resolveScaled(_ font: Font, scale: ReaderFontScale) -> Font {
        table(for: scale).lookup[font] ?? font
    }

    // MARK: Curated Reader Typography Helpers (Single Harmonious Pairing)

    public static func readerTitle(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerTitleSerif : t.readerTitleDefault
    }

    public static func readerHeading(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerHeadingSerif : t.readerHeadingDefault
    }

    public static func readerLead(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerLeadSerif : t.readerLeadDefault
    }

    public static func readerBody(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerBodySerif : t.readerBodyDefault
    }

    public static func readerCode(scale: ReaderFontScale) -> Font {
        table(for: scale).readerCode
    }

    /// Resolves weight respecting iPadOS Bold Text accessibility preference.
    public static func weight(
        for legibilityWeight: LegibilityWeight?,
        regular: Font.Weight = .regular,
        bold: Font.Weight = .semibold
    ) -> Font.Weight {
        legibilityWeight == .bold ? bold : regular
    }
}

// MARK: - Concentric Studio Radius Scale (Strictly 5 Canonical Tokens)

public enum StudioRadius {
    public static let xs: CGFloat = 6      // inline badges, code pills, micro chips
    public static let sm: CGFloat = 10     // sidebar rows, nested buttons, input wells (14 - 4 concentric)
    public static let md: CGFloat = 14     // cards, code plates, callouts, popovers
    public static let lg: CGFloat = 18     // hero stages, modal sheets, major panels
    public static let pill: CGFloat = 999  // full-capsule actions & filter chips
}

// MARK: - Studio Layout Metrics

public enum EditorialMetrics {
    /// Focused monograph reading measure (~66ch).
    public static let proseFocusedWidth: CGFloat = 680

    /// Spacious reading measure (~74ch).
    public static let proseSpaciousWidth: CGFloat = 740

    /// Default reading measure.
    public static let proseMaxWidth: CGFloat = 710

    /// Breakout plate maximum width for reduction steppers and wide contrasts.
    public static let breakoutMaxWidth: CGFloat = 940

    /// Automatically adapts the reading measure to viewport width (eliminates manual width switches).
    public static func adaptiveReadingWidth(for viewportWidth: CGFloat) -> CGFloat {
        if viewportWidth >= 1040 {
            return 740
        } else if viewportWidth >= 820 {
            return 700
        } else {
            return min(max(viewportWidth - 48, 320), 660)
        }
    }

    /// Unified native NavigationSplitView sidebar ideal width across all 5 modules.
    public static let sidebarMinWidth: CGFloat = 272
    public static let sidebarIdealWidth: CGFloat = 296
    public static let sidebarMaxWidth: CGFloat = 340

    /// Corner radius for sculptural plates and code wells.
    public static let plateCornerRadius: CGFloat = StudioRadius.md

    /// Corner radius for unified sidebar rows.
    public static let sidebarRowCornerRadius: CGFloat = StudioRadius.sm

    /// Corner radius for badges and tactile chips.
    public static let chipCornerRadius: CGFloat = StudioRadius.xs

    /// Minimum HIG touch target size.
    public static let minTapTarget: CGFloat = 44
}

// MARK: - Native Apple Studio Button Styles

/// Zero-`@Environment` 120fps sidebar row press style shared across all 5 studio sidebars (including Reader).
public struct StudioSidebarRowButtonStyle: ButtonStyle {
    public let reduceMotion: Bool

    public init(reduceMotion: Bool = false) {
        self.reduceMotion = reduceMotion
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.985 : 1.0))
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.82),
                value: configuration.isPressed
            )
    }
}

/// Zero-`@Environment` 120fps scroll-safe tactile press detent for Reader & high-density buttons.
public struct StudioLiteTactileButtonStyle: ButtonStyle {
    public let reduceMotion: Bool
    public let pressedScale: CGFloat
    public let pressedOpacity: Double

    public init(
        reduceMotion: Bool = false,
        pressedScale: CGFloat = 0.96,
        pressedOpacity: Double = 0.88
    ) {
        self.reduceMotion = reduceMotion
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Reusable GPU-composited tactile spring press style (zero layout shift, Reduce-Motion aware).
public struct StudioTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var pressedScale: CGFloat
    public var pressedOpacity: Double

    public init(pressedScale: CGFloat = 0.97, pressedOpacity: Double = 0.86) {
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

public struct EditorialPrimaryButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
            .foregroundStyle(palette.accentForeground)
            .lineLimit(1)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.accentDeep : palette.accent)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Tonal architectural secondary button (clean tactile capsule with >=44pt hit area and spring press feedback).
public struct EditorialOutlineButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool
    public var tint: Color?

    public init(compact: Bool = false, tint: Color? = nil) {
        self.compact = compact
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        let fg = tint ?? palette.ink
        let fillColor: Color = {
            if let tint {
                return tint.opacity(configuration.isPressed ? 0.20 : 0.11)
            }
            return configuration.isPressed ? palette.linen : palette.folio
        }()

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(fillColor)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.5
                    )
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

public struct EditorialGhostButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var tint: Color?

    public init(tint: Color? = nil) {
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EditorialFonts.captionProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(tint ?? palette.secondaryInk)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.linen : Color.clear)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}
