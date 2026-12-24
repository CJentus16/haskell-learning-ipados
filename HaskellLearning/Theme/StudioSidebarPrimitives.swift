import SwiftUI
import UIKit

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

/// Lightweight UIKit bridge attached inside `StudioSidebarStyleModifier` that disables
/// `UIScrollView.delaysContentTouches` (removing ~120–150ms iPadOS tap hold latency) while
/// keeping `canCancelContentTouches = true` so scrolling over rows never blocks drags.
private struct SidebarListScrollTuner: UIViewRepresentable {
    @MainActor
    final class Coordinator {
        weak var tunedScrollView: UIScrollView?
    }

    final class ProbeView: UIView {
        var onAttachToWindow: (@MainActor () -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onAttachToWindow?()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        let coordinator = context.coordinator
        let tuneAction: @MainActor () -> Void = { [weak uiView, weak coordinator] in
            guard let uiView, let coordinator else { return }
            Self.tuneEnclosingScrollViews(from: uiView, coordinator: coordinator)
        }
        uiView.onAttachToWindow = {
            tuneAction()
            Task { @MainActor in
                tuneAction()
            }
        }
        guard uiView.window != nil else { return }
        if coordinator.tunedScrollView?.window == nil {
            tuneAction()
        }
    }

    @MainActor
    private static func tuneEnclosingScrollViews(from probe: UIView, coordinator: Coordinator) {
        // 1. Check direct ancestor chain first (e.g. if embedded inside a ScrollView/List cell).
        var cursor: UIView? = probe.superview
        var steps = 0
        while let current = cursor, steps < 8 {
            if let scrollView = current as? UIScrollView {
                applyTuning(to: scrollView, coordinator: coordinator)
                return
            }
            if current is UIWindow { break }
            cursor = current.superview
            steps += 1
        }

        // 2. Otherwise inspect the immediate sidebar hosting container for SwiftUI List's UICollectionView.
        var host: UIView = probe
        var hostSteps = 0
        while let parent = host.superview, hostSteps < 6 {
            if parent is UIWindow { break }
            host = parent
            hostSteps += 1
            if host.next is UIViewController {
                break
            }
        }

        var stack: [UIView] = [host]
        var visited = 0
        while let current = stack.popLast(), visited < 48 {
            visited += 1
            if let scrollView = current as? UIScrollView {
                applyTuning(to: scrollView, coordinator: coordinator)
            }
            if !current.subviews.isEmpty {
                stack.append(contentsOf: current.subviews)
            }
        }
    }

    @MainActor
    private static func applyTuning(to scrollView: UIScrollView, coordinator: Coordinator) {
        if scrollView.delaysContentTouches {
            scrollView.delaysContentTouches = false
        }
        if !scrollView.canCancelContentTouches {
            scrollView.canCancelContentTouches = true
        }
        if coordinator.tunedScrollView == nil || scrollView is UICollectionView {
            coordinator.tunedScrollView = scrollView
        }
    }
}

/// Process-wide O(1) weak registry mapping each workspace `AppMode` to its sidebar search `UITextField`.
/// Replaces full sidebar `UIView` subtree walks during keep-alive mode switches (`< 0.01ms` sync).
@MainActor
public final class StudioSidebarSearchFieldRegistry {
    public static let shared = StudioSidebarSearchFieldRegistry()

    private final class WeakTextFieldBox {
        weak var textField: UITextField?
        init(_ textField: UITextField) {
            self.textField = textField
        }
    }

    private var fieldsByMode: [AppMode: WeakTextFieldBox] = [:]

    private init() {}

    public func register(_ textField: UITextField, for mode: AppMode) {
        fieldsByMode[mode] = WeakTextFieldBox(textField)
    }

    public func unregister(_ textField: UITextField, for mode: AppMode) {
        if fieldsByMode[mode]?.textField === textField {
            fieldsByMode.removeValue(forKey: mode)
        }
    }

    public func syncAccessibility(activeMode: AppMode) {
        var staleModes: [AppMode] = []
        for (mode, box) in fieldsByMode {
            guard let textField = box.textField else {
                staleModes.append(mode)
                continue
            }
            let isActiveField = (mode == activeMode)
            if textField.isAccessibilityElement != isActiveField {
                textField.isAccessibilityElement = isActiveField
            }
            if textField.accessibilityElementsHidden != !isActiveField {
                textField.accessibilityElementsHidden = !isActiveField
            }
            if textField.isUserInteractionEnabled != isActiveField {
                textField.isUserInteractionEnabled = isActiveField
            }
            if !isActiveField && textField.isFirstResponder {
                textField.resignFirstResponder()
            }
        }
        for mode in staleModes {
            fieldsByMode.removeValue(forKey: mode)
        }
    }
}

/// Scoped O(1) probe anchored directly behind `StudioSidebarSearchField`'s `TextField` that
/// registers the backing `UITextField` in `StudioSidebarSearchFieldRegistry` once on attach.
private struct SidebarSearchFieldRegistrationBridge: UIViewRepresentable {
    let mode: AppMode?
    let accessibilityIdentifier: String?
    let activeMode: AppMode?

    @MainActor
    final class Coordinator {
        weak var registeredField: UITextField?
        var registeredMode: AppMode?

        func cleanup() {
            if let field = registeredField, let mode = registeredMode {
                StudioSidebarSearchFieldRegistry.shared.unregister(field, for: mode)
            }
            registeredField = nil
            registeredMode = nil
        }
    }

    final class ProbeView: UIView {
        var onAttachToWindow: (@MainActor () -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onAttachToWindow?()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        guard let mode else { return }
        let coordinator = context.coordinator
        let targetId = accessibilityIdentifier
        let currentActiveMode = activeMode

        let registerAction: @MainActor () -> Void = { [weak uiView, weak coordinator] in
            guard let uiView, let coordinator else { return }
            Self.locateAndRegister(
                from: uiView,
                mode: mode,
                accessibilityIdentifier: targetId,
                activeMode: currentActiveMode,
                coordinator: coordinator
            )
        }

        uiView.onAttachToWindow = {
            registerAction()
            Task { @MainActor in
                registerAction()
            }
        }

        guard uiView.window != nil else { return }
        if coordinator.registeredField == nil || coordinator.registeredMode != mode {
            registerAction()
        }
    }

    static func dismantleUIView(_ uiView: ProbeView, coordinator: Coordinator) {
        coordinator.cleanup()
    }

    @MainActor
    private static func locateAndRegister(
        from probe: UIView,
        mode: AppMode,
        accessibilityIdentifier: String?,
        activeMode: AppMode?,
        coordinator: Coordinator
    ) {
        if let existing = coordinator.registeredField,
           existing.window != nil,
           coordinator.registeredMode == mode {
            if let activeMode {
                StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: activeMode)
            }
            return
        }

        // Climb at most 2 parents (ProbeView -> PlatformViewHost -> search field container) so
        // we inspect ONLY the 40pt search row rather than the enclosing sidebar UICollectionView.
        var container: UIView = probe
        for _ in 0..<2 {
            guard let parent = container.superview, !(parent is UIWindow) else { break }
            container = parent
            if let found = findTextField(in: container, matching: accessibilityIdentifier, budget: 16) {
                coordinator.registeredField = found
                coordinator.registeredMode = mode
                StudioSidebarSearchFieldRegistry.shared.register(found, for: mode)
                if let activeMode {
                    StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: activeMode)
                }
                return
            }
        }
    }

    @MainActor
    private static func findTextField(
        in root: UIView,
        matching identifier: String?,
        budget: Int
    ) -> UITextField? {
        var fallback: UITextField?
        var stack: [UIView] = [root]
        var remaining = budget
        while let current = stack.popLast(), remaining > 0 {
            remaining -= 1
            if let textField = current as? UITextField {
                if let identifier, !identifier.isEmpty {
                    if textField.accessibilityIdentifier == identifier {
                        return textField
                    }
                    if fallback == nil {
                        fallback = textField
                    }
                } else {
                    return textField
                }
                continue
            }
            if !current.subviews.isEmpty {
                stack.append(contentsOf: current.subviews)
            }
        }
        return fallback
    }
}

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    public let title: String?

    public init(title: String? = nil) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        // Deliberately omits `.navigationTitle` so keep-alive sidebars hosted inside
        // RootShellView's persistent ZStack never emit competing UINavigationItem title preferences.
        content
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(palette.sidebarBackground.ignoresSafeArea())
            .background(
                SidebarListScrollTuner()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            )
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 5 workspace sidebars.
    func studioSidebarStyle(title: String? = nil) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

/// Lightweight, pinned native Apple-style search field for all 5 workspace sidebars.
/// Replaces `.searchable` / `UISearchController` so keep-alive tab switches never tear down
/// navigation search bars and typing never triggers `List` header relayout.
/// When left idle and unfocused on the active workspace, gently reveals a crisp 32-bit
/// frosted-rink pixel-art easter egg (`StudioPixelSearchEasterEgg`) that freezes its 60fps
/// timeline on Frame 0 and dissolves via pure-GPU alpha (zero `UITextField` live blur!)
/// immediately on pointer hover, touch-down, focus, typing, or workspace switch.
public struct StudioSidebarSearchField: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isStudioSidebarVisible) private var isStudioSidebarVisible
    @Environment(\.owningWorkspaceMode) private var owningWorkspaceMode
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @FocusState private var isFocused: Bool

    @State private var isHovered: Bool = false
    @GestureState private var isPointerDown: Bool = false
    @State private var isEasterEggMounted: Bool = false
    @State private var isEasterEggRunning: Bool = false
    @State private var isDismissingEasterEgg: Bool = false
    @State private var isIceCoveringPrompt: Bool = false
    @State private var easterEggOpacity: Double = 0.0
    @State private var unmountTask: Task<Void, Never>? = nil
    @State private var interactionNonce: Int = 0

    @Binding public var text: String
    public let prompt: String
    public let accessibilityIdentifier: String?
    public let isActiveWorkspace: Bool

    public init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil,
        isActiveWorkspace: Bool = true
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
        self.isActiveWorkspace = isActiveWorkspace
    }

    private struct IdleTriggerKey: Equatable {
        let canShow: Bool
        let isDebugFast: Bool
        let nonce: Int
    }

    #if DEBUG
    /// Optional QA launch argument `-debugFrostInProgress <0.0..1.0>` (or `--debug-frost-progress=<0.0..1.0>` /
    /// `--debug-frost-progress <0.0..1.0>`) parsed once so automated QA can capture deterministic mid-freeze frames.
    private static let debugFrostInProgressOverride: Double? = {
        let args = ProcessInfo.processInfo.arguments
        for (index, arg) in args.enumerated() {
            let raw: String?
            if arg.hasPrefix("--debug-frost-progress=") {
                raw = String(arg.dropFirst("--debug-frost-progress=".count))
            } else if arg.hasPrefix("-debugFrostInProgress=") {
                raw = String(arg.dropFirst("-debugFrostInProgress=".count))
            } else if (arg == "-debugFrostInProgress" || arg == "--debug-frost-progress"),
                      index + 1 < args.count {
                raw = args[index + 1]
            } else {
                raw = nil
            }
            if let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
               let parsed = Double(value),
               parsed.isFinite {
                return min(max(parsed, 0.0), 1.0)
            }
        }
        return nil
    }()
    #endif

    private var debugEasterEggFrostProgress: Double? {
        #if DEBUG
        return Self.debugFrostInProgressOverride
        #else
        return nil
        #endif
    }

    private var isDebugFastEasterEgg: Bool {
        #if DEBUG
        return (store?.debugShowPixelEasterEgg ?? false) || (Self.debugFrostInProgressOverride != nil)
        #else
        return false
        #endif
    }

    private var debugEasterEggScene: String? {
        #if DEBUG
        return store?.debugPixelEasterEggScene
        #else
        return nil
        #endif
    }

    private var debugEasterEggOffset: Double? {
        #if DEBUG
        return store?.debugPixelEasterEggOffset
        #else
        return nil
        #endif
    }

    private var canShowEasterEgg: Bool {
        isActiveWorkspace
            && isStudioSidebarVisible
            && text.isEmpty
            && !isFocused
            && !isHovered
            && !isPointerDown
            && !reduceMotion
            && scenePhase == .active
    }

    private var shouldDimPromptForIce: Bool {
        isEasterEggMounted && !isDismissingEasterEgg && easterEggOpacity > 0.01 && isIceCoveringPrompt
    }

    private var idleTriggerKey: IdleTriggerKey {
        IdleTriggerKey(
            canShow: canShowEasterEgg,
            isDebugFast: isDebugFastEasterEgg,
            nonce: canShowEasterEgg ? interactionNonce : 0
        )
    }

    private func unmountEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }
        unmountTask?.cancel()
        unmountTask = nil
        guard isEasterEggMounted || isEasterEggRunning || isDismissingEasterEgg || isIceCoveringPrompt || easterEggOpacity > 0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isEasterEggRunning = false
            isIceCoveringPrompt = false
            easterEggOpacity = 0.0
            isEasterEggMounted = false
            isDismissingEasterEgg = false
        }
    }

    /// Zero-hitch interrupt dismissal:
    /// 1. Deduplicated via `guard isEasterEggMounted && !isDismissingEasterEgg` so touch-down,
    ///    hover, focus, and `canShowEasterEgg` never fire competing transactions on the same frame.
    /// 2. Immediately freezes `isEasterEggRunning = false` (0 more 60fps `TimelineView` ticks).
    /// 3. Fades ONLY `.opacity(0)` on a `.compositingGroup()` layer over `0.15s .easeOut`
    ///    (pure GPU alpha, zero CoreAnimation blur on `UITextField`) and unmounts cleanly 180ms later.
    private func dismissEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }

        let requiresInstantTearDown = reduceMotion
            || !isActiveWorkspace
            || !isStudioSidebarVisible
            || scenePhase != .active

        if requiresInstantTearDown {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        guard isEasterEggMounted && !isDismissingEasterEgg else { return }

        if easterEggOpacity <= 0.001 {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        unmountTask?.cancel()
        unmountTask = nil

        // Frame 0: Freeze 120Hz TimelineView immediately inside a non-animated transaction,
        // then start the pure-GPU 0.15s alpha dissolve on the composited overlay layer.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isDismissingEasterEgg = true
            isEasterEggRunning = false
        }
        isIceCoveringPrompt = false
        easterEggOpacity = 0.0

        unmountTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, isDismissingEasterEgg else { return }
            var teardown = Transaction()
            teardown.disablesAnimations = true
            withTransaction(teardown) {
                isEasterEggMounted = false
                isDismissingEasterEgg = false
            }
            unmountTask = nil
        }
    }

    public var body: some View {
        let fieldShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)

        searchInputRow
            // Strictly 100% unblurred at all times (zero live CoreAnimation Gaussian blur on UITextField!).
            // Prompt stays 100% crisp during Stage 1–2 (perimeter rim + top-right frost fern), then
            // softens gracefully via pure-GPU opacity as Stage 3's translucent ice sheet creeps inward.
            .opacity(shouldDimPromptForIce ? 0.42 : 1.0)
            .transaction(value: shouldDimPromptForIce) { tx in
                if reduceMotion || debugEasterEggFrostProgress != nil {
                    tx.animation = nil
                } else {
                    tx.disablesAnimations = false
                    tx.animation = shouldDimPromptForIce
                        ? .easeInOut(duration: 2.2)
                        : .easeOut(duration: 0.15)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 40)
            .background(
                fieldShape
                    .fill(palette.linen)
            )
            .overlay(
                fieldShape
                    .strokeBorder(
                        isFocused
                            ? palette.accent.opacity(0.65)
                            : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: isFocused ? 1.0 : (palette.isHighContrast ? 1.0 : 0.5)
                    )
                    .allowsHitTesting(false)
            )
            .overlay {
                easterEggOverlay(shape: fieldShape)
            }
            .contentShape(fieldShape)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    dismissEasterEggImmediately()
                } else if canShowEasterEgg {
                    interactionNonce &+= 1
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPointerDown) { _, state, _ in
                        if !state {
                            state = true
                        }
                    }
                    .onEnded { _ in
                        if canShowEasterEgg {
                            interactionNonce &+= 1
                        }
                    }
            )
            .onChange(of: isPointerDown) { _, down in
                if down {
                    dismissEasterEggImmediately()
                }
            }
            .onChange(of: isFocused) { _, focused in
                if focused {
                    dismissEasterEggImmediately()
                }
            }
            .onChange(of: text) { _, newValue in
                if !newValue.isEmpty {
                    dismissEasterEggImmediately()
                }
            }
            .onChange(of: canShowEasterEgg) { _, allowed in
                if !allowed {
                    dismissEasterEggImmediately(resetTimer: false)
                }
            }
            .onDisappear {
                unmountEasterEggImmediately()
            }
            .task(id: idleTriggerKey) {
                await runIdleEasterEggMonitor()
            }
    }

    private var searchInputRow: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)
                .onTapGesture {
                    dismissEasterEggImmediately()
                    isFocused = true
                }

            TextField(prompt, text: $text)
                .font(EditorialFonts.scaled(13.5, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
                .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))
                .background {
                    if let mode = owningWorkspaceMode {
                        SidebarSearchFieldRegistrationBridge(
                            mode: mode,
                            accessibilityIdentifier: accessibilityIdentifier,
                            activeMode: store?.activeMode
                        )
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }

            if !text.isEmpty {
                Button {
                    StudioHaptics.selection()
                    dismissEasterEggImmediately()
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
    }

    @ViewBuilder
    private func easterEggOverlay(shape: RoundedRectangle) -> some View {
        if isEasterEggMounted {
            StudioPixelSearchEasterEgg(
                isDark: palette.isDark,
                isHighContrast: palette.isHighContrast,
                isRunning: isEasterEggRunning,
                debugScene: debugEasterEggScene,
                debugOffset: debugEasterEggOffset,
                debugFrostProgress: debugEasterEggFrostProgress,
                onIceCoverChange: { covered in
                    guard isEasterEggMounted, !isDismissingEasterEgg else { return }
                    if isIceCoveringPrompt != covered {
                        isIceCoveringPrompt = covered
                    }
                }
            )
            .clipShape(shape)
            .compositingGroup()
            .opacity(easterEggOpacity)
            .transaction(value: easterEggOpacity) { tx in
                if reduceMotion || easterEggOpacity > 0 {
                    // Entrance animation is driven directly from 0% frost inside the single 120Hz
                    // TimelineView (`drawFrostEntrance`), so mounting reveals instantaneously without
                    // double-fading; dismissal dissolves cleanly via pure-GPU 0.15s alpha.
                    tx.animation = nil
                } else {
                    tx.disablesAnimations = false
                    tx.animation = .easeOut(duration: 0.15)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func runIdleEasterEggMonitor() async {
        guard idleTriggerKey.canShow else {
            dismissEasterEggImmediately(resetTimer: false)
            return
        }
        guard !isEasterEggMounted || isDismissingEasterEgg else { return }

        let delayNanoseconds: UInt64 = idleTriggerKey.isDebugFast
            ? 150_000_000
            : 45_000_000_000
        do {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        } catch {
            return
        }
        // Wait quietly if the Reader is mid-scroll when the 45s idle timer expires so
        // mounting the pixel diorama never steals a frame from 120Hz scrolling.
        while !Task.isCancelled && (store?.isReaderActivelyScrolling ?? false) {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard !Task.isCancelled, canShowEasterEgg else { return }

        unmountTask?.cancel()
        unmountTask = nil

        let debugFrost = debugEasterEggFrostProgress
        let hasDebugSceneOverride = (debugFrost == nil)
            && ((debugEasterEggScene != nil) || (debugEasterEggOffset != nil))

        // Mount invisibly on Frame 0 so SwiftUI prepares the overlay layer before releasing the
        // 120Hz freeze-in choreography (or frozen QA snapshot frame).
        var mountTx = Transaction()
        mountTx.disablesAnimations = true
        withTransaction(mountTx) {
            isDismissingEasterEgg = false
            isEasterEggRunning = false
            isIceCoveringPrompt = false
            if !isEasterEggMounted {
                easterEggOpacity = 0.0
                isEasterEggMounted = true
            }
        }

        try? await Task.sleep(nanoseconds: 16_000_000)
        guard !Task.isCancelled, canShowEasterEgg, isEasterEggMounted, !isDismissingEasterEgg else {
            return
        }

        var revealTx = Transaction()
        revealTx.disablesAnimations = true
        withTransaction(revealTx) {
            easterEggOpacity = 1.0
            if let debugFrost {
                // Deterministic QA snapshot at exact requested freeze-in progress [0.0..1.0]
                isEasterEggRunning = false
                isIceCoveringPrompt = (debugFrost >= 0.48)
            } else if hasDebugSceneOverride {
                // Existing Wave 37 QA hooks (`--debug-pixel-scene` / `--debug-pixel-offset`)
                // jump straight past freeze-in into the requested diorama story frame.
                isEasterEggRunning = true
                isIceCoveringPrompt = true
            } else {
                // Full 4-stage organic freeze-in choreography (`0.00–4.90s` frost + `0.75s` breath
                // -> diorama), all driven inside the single 120Hz TimelineView!
                isEasterEggRunning = true
                isIceCoveringPrompt = false
            }
        }
    }
}

struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        VStack(alignment: .leading, spacing: 8) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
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
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: clamped
                    )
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

/// Borderless Apple-native tonal filter chip with pure-GPU spring pill fill (zero `matchedGeometryEffect`).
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
        glideNamespace: Namespace.ID? = nil,
        glideID: String = "studioSidebarFilterActivePill",
        action: @escaping () -> Void
    ) {
        _ = glideNamespace
        _ = glideID
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            if !isSelected {
                StudioHaptics.selection()
            }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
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
                        .font(EditorialFonts.monoBadge.monospacedDigit())
                        .opacity(isSelected ? 0.92 : 0.78)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: count
                        )
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                    Capsule(style: .continuous)
                        .fill(palette.accent)
                        .opacity(isSelected ? 1 : 0)
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: isSelected
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips with pure-GPU spring pill transitions.
public struct StudioSidebarFilterStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal) {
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
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: selection
            )
            .padding(.vertical, 1)
        }
        .scrollIndicators(.hidden)
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}

/// Unified native iPadOS sidebar row shared identically across all 5 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// automatic `@Environment(\.studioFontScale)` typography scaling, zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let titleLineLimit: Int?
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.titleLineLimit = titleLineLimit
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.scaledCode(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.scaled(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 12.5,
                            lineSpacing: 1.5,
                            lineLimit: titleLineLimit,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(isSelected: isSelected, reduceMotion: reduceMotion)
                    .padding(.leading, 2.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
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
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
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
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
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
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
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
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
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
    @Environment(\.studioFontScale) private var fontScale

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String = "",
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
                .font(.system(size: fontScale.scaledPoints(20), weight: .regular))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.center)
            }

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

// MARK: - Wave 29/33 Unified Sidebar Motion Primitives (Rail, On-Demand Pure-GPU Pulse, Filter Settle)

private struct StudioSidebarSelectionRailLeaf: View {
    let isSelected: Bool
    let reduceMotion: Bool
    let color: Color

    var body: some View {
        Capsule(style: .continuous)
            .fill(color)
            .frame(width: 2.5, height: 18)
            .scaleEffect(x: 1.0, y: isSelected ? 1.0 : 0.2, anchor: .center)
            .opacity(isSelected ? 1.0 : 0.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
                value: isSelected
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioSidebarEnvironmentSelectionRail: View {
    @Environment(\.editorialPalette) private var palette

    let isSelected: Bool
    let reduceMotion: Bool

    var body: some View {
        StudioSidebarSelectionRailLeaf(
            isSelected: isSelected,
            reduceMotion: reduceMotion,
            color: palette.accent
        )
    }
}

/// Constant-topology `2.5×18pt` sidebar selection rail that blooms vertically (`scaleY: 0.2→1.0`)
/// with a crisp `spring(0.28, 0.84)` — zero structural insert/remove churn across all 5 sidebars.
/// When `palette` (or `accentColor`) is passed explicitly, renders a strict zero-`@Environment` leaf.
public struct StudioSidebarSelectionRail: View {
    public let isSelected: Bool
    public let reduceMotion: Bool
    public var accentColor: Color?
    public var palette: EditorialPalette?

    public init(
        isSelected: Bool,
        reduceMotion: Bool = false,
        accentColor: Color? = nil,
        palette: EditorialPalette? = nil
    ) {
        self.isSelected = isSelected
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
        self.palette = palette
    }

    @ViewBuilder
    public var body: some View {
        if let resolvedColor = accentColor ?? palette?.accent {
            StudioSidebarSelectionRailLeaf(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                color: resolvedColor
            )
        } else {
            StudioSidebarEnvironmentSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion
            )
        }
    }
}

private struct StudioSidebarPulseKeyframe {
    var innerScale: CGFloat = 0.65
    var innerOpacity: Double = 0.0
    var outerScale: CGFloat = 0.82
    var outerOpacity: Double = 0.0
}

private struct StudioSidebarActivePulseRings: View {
    let color: Color
    let baseSize: CGFloat
    let runToken: Int

    @State private var animTrigger: Int = 0

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(color, lineWidth: 1.1)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: animTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.innerScale)
                        .opacity(frame.innerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.innerScale) {
                        CubicKeyframe(1.92, duration: 0.26)
                    }
                    KeyframeTrack(\.innerOpacity) {
                        LinearKeyframe(0.56, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.215)
                    }
                }

            Circle()
                .strokeBorder(color, lineWidth: 0.75)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: animTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.outerScale)
                        .opacity(frame.outerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.outerScale) {
                        LinearKeyframe(0.82, duration: 0.035)
                        CubicKeyframe(2.15, duration: 0.245)
                    }
                    KeyframeTrack(\.outerOpacity) {
                        LinearKeyframe(0.0, duration: 0.035)
                        LinearKeyframe(0.30, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.20)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            animTrigger &+= 1
        }
        .onChange(of: runToken) { _, _ in
            animTrigger &+= 1
        }
    }
}

private struct StudioSidebarEnvironmentActivePulseRings: View {
    @Environment(\.editorialPalette) private var palette

    let baseSize: CGFloat
    let runToken: Int

    var body: some View {
        StudioSidebarActivePulseRings(
            color: palette.accent,
            baseSize: baseSize,
            runToken: runToken
        )
    }
}

/// Unified one-shot ~280ms pure-GPU dual-ring selection pulse.
/// Strictly mounts its `KeyframeAnimator` `Circle`s ONLY while a pulse is actively playing
/// (`trigger > 0 && isPulsing`), eliminating permanently idle `KeyframeAnimator`s across sidebar rows.
public struct StudioSidebarSelectPulse: View {
    public let trigger: Int
    public let reduceMotion: Bool
    public var accentColor: Color?
    public var baseSize: CGFloat
    public var palette: EditorialPalette?

    @State private var isPulsing: Bool = false
    @State private var pulseClearTask: Task<Void, Never>?

    public init(
        trigger: Int,
        reduceMotion: Bool = false,
        accentColor: Color? = nil,
        baseSize: CGFloat = 9,
        palette: EditorialPalette? = nil
    ) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
        self.baseSize = baseSize
        self.palette = palette
    }

    public var body: some View {
        Group {
            if !reduceMotion && trigger > 0 && isPulsing {
                if let resolvedColor = accentColor ?? palette?.accent {
                    StudioSidebarActivePulseRings(
                        color: resolvedColor,
                        baseSize: baseSize,
                        runToken: trigger
                    )
                } else {
                    StudioSidebarEnvironmentActivePulseRings(
                        baseSize: baseSize,
                        runToken: trigger
                    )
                }
            } else {
                Color.clear
                    .frame(width: baseSize, height: baseSize)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, newTrigger in
            pulseClearTask?.cancel()
            pulseClearTask = nil
            guard !reduceMotion, newTrigger > 0 else {
                if isPulsing { isPulsing = false }
                return
            }
            if !isPulsing {
                isPulsing = true
            }
            pulseClearTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 320_000_000)
                guard !Task.isCancelled else { return }
                isPulsing = false
                pulseClearTask = nil
            }
        }
        .onDisappear {
            pulseClearTask?.cancel()
            pulseClearTask = nil
            if isPulsing {
                isPulsing = false
            }
        }
    }
}

private struct StudioSidebarFilterSettleKeyframe {
    var opacity: Double = 1.0
    var offsetY: CGFloat = 0.0
}

/// Reusable pure-GPU 240ms editorial cross-fade (`0.78→1.0`) + `4pt` vertical spring settle
/// when switching sidebar filter chips, categories, or scopes (0% idle CPU after completion).
public struct StudioSidebarFilterSettleModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let trigger: Trigger
    public let reduceMotion: Bool

    @State private var settleNonce: Int = 0

    public init(trigger: Trigger, reduceMotion: Bool = false) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        let disabled = reduceMotion || envReduceMotion

        content
            .keyframeAnimator(
                initialValue: StudioSidebarFilterSettleKeyframe(),
                trigger: disabled ? 0 : settleNonce
            ) { view, frame in
                view
                    .opacity(frame.opacity)
                    .offset(y: frame.offsetY)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.78, duration: 0.001)
                    CubicKeyframe(1.0, duration: 0.20)
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(4.0, duration: 0.001)
                    SpringKeyframe(0.0, duration: 0.24, spring: Spring(response: 0.24, dampingRatio: 0.88))
                }
            }
            .onChange(of: trigger) { _, _ in
                guard !disabled else { return }
                settleNonce &+= 1
            }
    }
}

public extension View {
    /// Applies the unified pure-GPU 240ms sidebar filter settle whenever `trigger` changes.
    func studioSidebarFilterSettle<Trigger: Equatable>(
        trigger: Trigger,
        reduceMotion: Bool = false
    ) -> some View {
        modifier(StudioSidebarFilterSettleModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}
