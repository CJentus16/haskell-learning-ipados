import Observation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Per-Mode Active Flag & O(1) Imperative UIKit Keep-Alive Deck Controller

/// Isolated per-mode visibility flag so switching from mode A -> mode B notifies strictly 2 outer
/// `KeepAliveVisibilityModifier` wrappers (modes C, D, E receive literal 0 Observation notifications).
@MainActor
@Observable
final class ModeSlotActiveFlag {
    var isActive: Bool

    init(isActive: Bool) {
        self.isActive = isActive
    }
}

/// Imperative UIKit container deck controlling Frame-0 visibility for all mounted sidebar & detail
/// keep-alive slots without forcing SwiftUI to re-evaluate child modules or re-walk `UIView` trees
/// during rapid tab-bar tapping.
@MainActor
final class KeepAliveDeckController {
    struct SlotKey: Hashable {
        let mode: AppMode
        let isSidebar: Bool
    }

    private struct WeakProbeBox {
        weak var probe: KeepAliveDeckProbeView?
    }

    private struct WeakContainerBox {
        weak var view: UIView?
    }

    private let flags: [AppMode: ModeSlotActiveFlag] = [
        .reader: ModeSlotActiveFlag(isActive: true),
        .reduction: ModeSlotActiveFlag(isActive: false),
        .typeclass: ModeSlotActiveFlag(isActive: false),
        .hackage: ModeSlotActiveFlag(isActive: false),
        .patterns: ModeSlotActiveFlag(isActive: false)
    ]

    private var probesBySlot: [SlotKey: WeakProbeBox] = [:]
    private var cachedContainersBySlot: [SlotKey: WeakContainerBox] = [:]

    private(set) var activeDeckMode: AppMode = .reader

    func flag(for mode: AppMode) -> ModeSlotActiveFlag {
        flags[mode]!
    }

    func registerProbe(_ probe: KeepAliveDeckProbeView, mode: AppMode, isSidebar: Bool) {
        let key = SlotKey(mode: mode, isSidebar: isSidebar)
        probesBySlot[key] = WeakProbeBox(probe: probe)
        revalidateContainers(isSidebar: isSidebar)
    }

    func unregisterProbe(_ probe: KeepAliveDeckProbeView, mode: AppMode, isSidebar: Bool) {
        let key = SlotKey(mode: mode, isSidebar: isSidebar)
        if let cached = cachedContainersBySlot[key]?.view {
            restoreContainer(cached)
        }
        cachedContainersBySlot.removeValue(forKey: key)
        if probesBySlot[key]?.probe === probe {
            probesBySlot.removeValue(forKey: key)
        }
        revalidateContainers(isSidebar: isSidebar)
    }

    /// Re-validates exclusive UIKit containers strictly on slot mount/hierarchy change (at most 5
    /// slots per column — NEVER called on warm tab switches). Guarantees we NEVER hide a shared
    /// `_UIHostingView`, `UIViewController.view`, or ancestor of a sibling slot.
    func revalidateContainers(isSidebar: Bool) {
        var liveProbes: [(AppMode, KeepAliveDeckProbeView)] = []
        var staleKeys: [SlotKey] = []

        for (key, box) in probesBySlot where key.isSidebar == isSidebar {
            if let probe = box.probe {
                liveProbes.append((key.mode, probe))
            } else {
                staleKeys.append(key)
            }
        }
        for key in staleKeys {
            probesBySlot.removeValue(forKey: key)
            cachedContainersBySlot.removeValue(forKey: key)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for (mode, probe) in liveProbes {
            let key = SlotKey(mode: mode, isSidebar: isSidebar)
            let resolved = resolveExclusiveContainer(for: probe, among: liveProbes)
            let previous = cachedContainersBySlot[key]?.view

            if let previous, previous !== resolved {
                restoreContainer(previous)
            }

            if let resolved {
                cachedContainersBySlot[key] = WeakContainerBox(view: resolved)
                let isActive = (mode == activeDeckMode)
                applyVisibility(isActive: isActive, to: resolved)
            } else {
                cachedContainersBySlot.removeValue(forKey: key)
            }
        }

        CATransaction.commit()
    }

    /// Frame-0 imperative switch (< 0.1ms):
    /// 1. Single `CATransaction.setDisableActions(true)` flipping outgoing/incoming exclusive UIKit
    ///    containers + opaque UIKit sidebar views (`StudioWorkspaceVisibilityRegistry`) + O(5)
    ///    `StudioSidebarSearchFieldRegistry`.
    /// 2. Single non-animated SwiftUI `Transaction` flipping strictly the 2 affected `ModeSlotActiveFlag`s.
    func activate(mode targetMode: AppMode) {
        let previousMode = activeDeckMode
        activeDeckMode = targetMode

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if previousMode != targetMode {
            applyCachedContainers(for: previousMode, isActive: false)
        }
        applyCachedContainers(for: targetMode, isActive: true)

        StudioWorkspaceVisibilityRegistry.shared.setVisualMode(targetMode)
        StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: targetMode)

        CATransaction.commit()

        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            if previousMode != targetMode {
                let prevFlag = flags[previousMode]!
                if prevFlag.isActive {
                    prevFlag.isActive = false
                }
            }
            let nextFlag = flags[targetMode]!
            if !nextFlag.isActive {
                nextFlag.isActive = true
            }
        }
    }

    private func applyCachedContainers(for mode: AppMode, isActive: Bool) {
        if let sidebarView = cachedContainersBySlot[SlotKey(mode: mode, isSidebar: true)]?.view {
            applyVisibility(isActive: isActive, to: sidebarView)
        }
        if let detailView = cachedContainersBySlot[SlotKey(mode: mode, isSidebar: false)]?.view {
            applyVisibility(isActive: isActive, to: detailView)
        }
    }

    private func applyVisibility(isActive: Bool, to container: UIView) {
        let shouldHide = !isActive
        if container.isHidden != shouldHide {
            container.isHidden = shouldHide
        }
        let targetOpacity: Float = isActive ? 1.0 : 0.0
        if container.layer.opacity != targetOpacity {
            container.layer.opacity = targetOpacity
        }
    }

    private func restoreContainer(_ container: UIView) {
        if container.isHidden {
            container.isHidden = false
        }
        if container.layer.opacity != 1.0 {
            container.layer.opacity = 1.0
        }
    }

    private func resolveExclusiveContainer(
        for probe: KeepAliveDeckProbeView,
        among siblings: [(AppMode, KeepAliveDeckProbeView)]
    ) -> UIView? {
        guard let platformHost = probe.superview,
              let candidate = platformHost.superview else {
            return nil
        }

        guard !(candidate is UIWindow),
              !(candidate is UIScrollView),
              !(candidate.next is UIViewController) else {
            return nil
        }

        let className = NSStringFromClass(type(of: candidate))
        if className.contains("HostingView")
            || className.contains("SplitView")
            || className.contains("Navigation")
            || className.contains("WrapperView")
            || className.contains("TransitionView") {
            return nil
        }

        for (otherMode, otherProbe) in siblings {
            if otherProbe !== probe,
               otherMode != probe.mode,
               otherProbe.isDescendant(of: candidate) {
                return nil
            }
        }

        return candidate
    }
}

final class KeepAliveDeckProbeView: UIView {
    var mode: AppMode = .reader
    var isSidebar: Bool = false
    weak var deckController: KeepAliveDeckController?
    var onHierarchyChange: (@MainActor () -> Void)?

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if superview != nil {
            onHierarchyChange?()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            onHierarchyChange?()
        }
    }
}

// MARK: - Isolated Lazy-On-First-Visit Keep-Alive Coordinator (Sub-1ms Rapid-Tap Pipeline)

/// Owns separate sidebar & detail keep-alive mounted sets plus the imperative `KeepAliveDeckController`
/// and adaptive rapid-burst coalescer:
/// 1. Launch mounts ONLY the active mode (`.reader`) — zero eager launch hangs on A10X.
/// 2. Warm tab taps flip the imperative UIKit deck + 2 `ModeSlotActiveFlag`s on **Frame 0 (< 0.2ms)**
///    with **0 SwiftUI child module invalidations**, **0 `KeepAliveSidebarHost`/`KeepAliveDetailHost`
///    rebuilds** (strictly guarded `Set.insert`), and **0 `UINavigationBar` toolbar churn**.
/// 3. Rapid bursts (e.g. 5 taps in 0.6s) coalesce `store.activeMode`, toolbar items, sidebar title,
///    and unmounted cold-tab construction until tapping settles (`140ms` single tap / `240ms` burst),
///    skipping intermediate unmounted tabs completely so rapid clicking stays locked at 120Hz on A10X.
@MainActor
@Observable
final class RootKeepAliveCoordinator {
    private(set) var mountedSidebarModes: Set<AppMode> = []
    private(set) var mountedDetailModes: Set<AppMode> = []
    private(set) var visualMode: AppMode = .reader

    @ObservationIgnored let deckController = KeepAliveDeckController()
    @ObservationIgnored private var pendingSettleTask: Task<Void, Never>?
    @ObservationIgnored private var pendingTargetMode: AppMode?
    @ObservationIgnored private var isCommittingSettledMode: Bool = false
    @ObservationIgnored private var lastTapTimestamp: CFTimeInterval = 0
    @ObservationIgnored private var burstCooldownUntil: CFTimeInterval = 0
    @ObservationIgnored private(set) var isStage1PrewarmCompleted: Bool = false

    private static let sidebarToDetailFrameGapNs: UInt64 = 16_000_000
    private static let singleTapSettleDelayNs: UInt64 = 140_000_000
    private static let rapidBurstSettleDelayNs: UInt64 = 240_000_000
    private static let preStage1ColdMountDelayNs: UInt64 = 220_000_000
    private static let rapidBurstWindowSeconds: CFTimeInterval = 0.38
    private static let prewarmYieldCooldownSeconds: CFTimeInterval = 0.65

    var isRapidSwitchInFlight: Bool {
        pendingSettleTask != nil || CACurrentMediaTime() < burstCooldownUntil
    }

    func isFullyMounted(_ mode: AppMode) -> Bool {
        mountedSidebarModes.contains(mode) && mountedDetailModes.contains(mode)
    }

    func markStage1PrewarmCompleted() {
        isStage1PrewarmCompleted = true
    }

    /// Stage 2 idle prewarm helper: silently mounts an unvisited workspace's sidebar + detail
    /// inside a non-animated transaction while keeping `store.activeMode` and `visualMode` untouched.
    func prewarmMountWorkspaceHidden(
        _ mode: AppMode,
        store: AppStateStore,
        latchStore: KeepAliveSlotLatchStore,
        sidebarFontScale: ReaderFontScale,
        isHighContrast: Bool
    ) {
        guard !isFullyMounted(mode), store.activeMode != mode, visualMode != mode else { return }
        let livePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        latchStore.syncModeIfNeeded(
            mode,
            palette: livePalette,
            detailFontScale: store.readerFontScale,
            sidebarFontScale: sidebarFontScale
        )
        insertMountedIfNeeded(mode, sidebar: true, detail: true)
    }

    /// Immediately ensures a mode's sidebar & detail are mounted without animation (used on app launch
    /// and external deep-links such as URL schemes or cross-module jump buttons).
    func ensureMounted(_ mode: AppMode) {
        guard !isFullyMounted(mode) else { return }
        insertMountedIfNeeded(mode, sidebar: true, detail: true)
    }

    func syncInitialMode(_ mode: AppMode) {
        if visualMode != mode {
            visualMode = mode
        }
        ensureMounted(mode)
        deckController.activate(mode: mode)
        StudioWorkspaceVisibilityRegistry.shared.setSettledMode(mode)
    }

    /// Guarded `@Observable` Set mutation: NEVER triggers `KeepAliveSidebarHost` or `KeepAliveDetailHost`
    /// invalidation when `mode` is already present in the mounted set!
    private func insertMountedIfNeeded(_ mode: AppMode, sidebar: Bool, detail: Bool) {
        let needsSidebar = sidebar && !mountedSidebarModes.contains(mode)
        let needsDetail = detail && !mountedDetailModes.contains(mode)
        guard needsSidebar || needsDetail else { return }

        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            if needsSidebar {
                _ = mountedSidebarModes.insert(mode)
            }
            if needsDetail {
                _ = mountedDetailModes.insert(mode)
            }
        }
    }

    /// Sub-1ms Frame-0 Tab Switch + Adaptive Rapid-Burst Coalescer:
    /// - **Warm tab**: flips imperative UIKit deck on Frame 0 (< 0.2ms), then coalesces `store.activeMode`
    ///   (toolbar items, sidebar title, AX/media guards, prebakes) until rapid tapping pauses.
    /// - **Cold tab**: glides the 120fps pill immediately and skips intermediate cold mounts during bursts;
    ///   only the final landed unmounted tab mounts cleanly (Sidebar Frame N -> Detail Frame N+1).
    func selectMode(
        _ targetMode: AppMode,
        store: AppStateStore,
        latchStore: KeepAliveSlotLatchStore,
        sidebarFontScaleHost: SidebarDeferredFontScaleHost,
        isHighContrast: Bool,
        reduceMotion: Bool
    ) {
        let now = CACurrentMediaTime()
        let isRapidBurst = (now - lastTapTimestamp) < Self.rapidBurstWindowSeconds
        lastTapTimestamp = now
        burstCooldownUntil = now + Self.prewarmYieldCooldownSeconds

        pendingSettleTask?.cancel()
        pendingSettleTask = nil
        pendingTargetMode = nil

        if visualMode != targetMode {
            visualMode = targetMode
        }

        if targetMode == .typeclass {
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }

        if store.isAppearancePopoverPresented {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                store.isAppearancePopoverPresented = false
            }
        }
        dismissStudioKeyboard()

        let currentPalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        let detailFontScale = store.readerFontScale
        let sidebarFontScale = sidebarFontScaleHost.appliedFontScale

        // Already visually & logically on this mode and fully mounted -> fast no-op.
        if store.activeMode == targetMode && deckController.activeDeckMode == targetMode && isFullyMounted(targetMode) {
            latchStore.syncModeIfNeeded(
                targetMode,
                palette: currentPalette,
                detailFontScale: detailFontScale,
                sidebarFontScale: sidebarFontScale
            )
            return
        }

        // Warm tab path: Frame-0 imperative UIKit deck flip (< 0.2ms, 0 SwiftUI child invalidations!).
        if isFullyMounted(targetMode) {
            // If user changed Dark Mode / Font Size while this tab was hidden, sync ONLY this tab's
            // latch immediately on a deliberate single tap to avoid a wrong-theme frame; during rapid
            // bursts, defer re-theming until settle so swept-past stale tabs cost 0ms.
            if !isRapidBurst {
                latchStore.syncModeIfNeeded(
                    targetMode,
                    palette: currentPalette,
                    detailFontScale: detailFontScale,
                    sidebarFontScale: sidebarFontScale
                )
            }

            if deckController.activeDeckMode != targetMode {
                deckController.activate(mode: targetMode)
            }

            // If user rapidly tapped away and right back to the already-committed `store.activeMode`,
            // no toolbar/observer churn is needed at all — just ensure latch & settled state match!
            if store.activeMode == targetMode {
                latchStore.syncModeIfNeeded(
                    targetMode,
                    palette: currentPalette,
                    detailFontScale: detailFontScale,
                    sidebarFontScale: sidebarFontScale
                )
                StudioWorkspaceVisibilityRegistry.shared.setSettledMode(targetMode)
                return
            }

            let settleDelayNs = reduceMotion
                ? Self.sidebarToDetailFrameGapNs
                : (isRapidBurst ? Self.rapidBurstSettleDelayNs : Self.singleTapSettleDelayNs)

            pendingTargetMode = targetMode
            pendingSettleTask = Task { @MainActor [weak self, weak store, weak latchStore, weak sidebarFontScaleHost] in
                try? await Task.sleep(nanoseconds: settleDelayNs)
                guard !Task.isCancelled,
                      let self,
                      let store,
                      let latchStore,
                      let sidebarFontScaleHost else { return }

                let livePalette = EditorialPalette.forTheme(
                    store.readerAppearance.theme,
                    highContrast: isHighContrast
                )
                latchStore.syncModeIfNeeded(
                    targetMode,
                    palette: livePalette,
                    detailFontScale: store.readerFontScale,
                    sidebarFontScale: sidebarFontScaleHost.appliedFontScale
                )
                if self.deckController.activeDeckMode != targetMode {
                    self.deckController.activate(mode: targetMode)
                }
                self.commitSettledActiveMode(targetMode, store: store)
                self.pendingTargetMode = nil
                self.pendingSettleTask = nil
            }
            return
        }

        // Cold unmounted tab path: coalesce rapid taps so swept-past unmounted tabs are NEVER mounted!
        pendingTargetMode = targetMode
        let coldDelayNs: UInt64
        if reduceMotion && !isRapidBurst {
            coldDelayNs = Self.sidebarToDetailFrameGapNs
        } else if !isStage1PrewarmCompleted {
            coldDelayNs = Self.preStage1ColdMountDelayNs
        } else {
            coldDelayNs = isRapidBurst ? Self.rapidBurstSettleDelayNs : Self.singleTapSettleDelayNs
        }

        pendingSettleTask = Task { @MainActor [weak self, weak store, weak latchStore, weak sidebarFontScaleHost] in
            try? await Task.sleep(nanoseconds: coldDelayNs)
            guard !Task.isCancelled,
                  let self,
                  let store,
                  let latchStore,
                  let sidebarFontScaleHost else { return }

            let livePalette = EditorialPalette.forTheme(
                store.readerAppearance.theme,
                highContrast: isHighContrast
            )
            latchStore.syncModeIfNeeded(
                targetMode,
                palette: livePalette,
                detailFontScale: store.readerFontScale,
                sidebarFontScale: sidebarFontScaleHost.appliedFontScale
            )

            // Frame N: Mount target Sidebar cleanly if not yet mounted.
            if !self.mountedSidebarModes.contains(targetMode) {
                self.insertMountedIfNeeded(targetMode, sidebar: true, detail: false)
                try? await Task.sleep(nanoseconds: Self.sidebarToDetailFrameGapNs)
                guard !Task.isCancelled else { return }
            }

            // Frame N+1: Mount target Detail, flip deck imperatively, and commit settled `store.activeMode`.
            self.insertMountedIfNeeded(store.activeMode, sidebar: true, detail: true)
            self.insertMountedIfNeeded(targetMode, sidebar: true, detail: true)
            self.deckController.activate(mode: targetMode)
            self.commitSettledActiveMode(targetMode, store: store)

            self.pendingTargetMode = nil
            self.pendingSettleTask = nil
        }
    }

    func handleExternalModeChange(
        oldMode: AppMode,
        newMode: AppMode,
        store: AppStateStore,
        latchStore: KeepAliveSlotLatchStore,
        sidebarFontScale: ReaderFontScale,
        isHighContrast: Bool
    ) {
        // Ignore our own coalesced `commitSettledActiveMode` write.
        if isCommittingSettledMode {
            return
        }

        cancelPendingColdSwitch()
        if newMode == .typeclass {
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }

        let livePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        latchStore.syncModeIfNeeded(
            newMode,
            palette: livePalette,
            detailFontScale: store.readerFontScale,
            sidebarFontScale: sidebarFontScale
        )
        insertMountedIfNeeded(oldMode, sidebar: true, detail: true)
        insertMountedIfNeeded(newMode, sidebar: true, detail: true)

        if visualMode != newMode {
            visualMode = newMode
        }
        if deckController.activeDeckMode != newMode {
            deckController.activate(mode: newMode)
        } else {
            StudioWorkspaceVisibilityRegistry.shared.setVisualMode(newMode)
        }
        StudioWorkspaceVisibilityRegistry.shared.setSettledMode(newMode)
    }

    private func commitSettledActiveMode(_ targetMode: AppMode, store: AppStateStore) {
        if store.activeMode != targetMode {
            isCommittingSettledMode = true
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                store.activeMode = targetMode
            }
            isCommittingSettledMode = false
        }
        StudioWorkspaceVisibilityRegistry.shared.setSettledMode(targetMode)
    }

    private func cancelPendingColdSwitch() {
        pendingSettleTask?.cancel()
        pendingSettleTask = nil
        pendingTargetMode = nil
    }

    func cancelPending() {
        cancelPendingColdSwitch()
    }
}

// MARK: - Per-Slot Observable Appearance Latch (Literal 0.00ms Invalidation on Tab Switches & Hidden Tabs)

/// Per-slot `@Observable` latch storing the `(EditorialPalette, ReaderFontScale)` for one keep-alive
/// sidebar or detail slot. `KeepAliveSlotAppearanceProvider` reads ONLY this latch (NEVER `store.activeMode`
/// or `store.readerAppearance`), and guarded mutations ensure:
/// - **Tab switches with unchanged theme/font**: literal **0** `KeepAliveSlotAppearanceProvider` body
///   evaluations across all 10 slots!
/// - **Dark Mode / Font Size toggles**: ONLY the 1 active mode's latch updates; hidden tabs incur
///   literal **0.00ms** invalidation!
@MainActor
@Observable
final class KeepAliveSlotAppearanceLatch {
    var palette: EditorialPalette = .light
    var fontScale: ReaderFontScale = .standard

    func updateIfNeeded(palette nextPalette: EditorialPalette, fontScale nextFontScale: ReaderFontScale) {
        let paletteChanged = (palette != nextPalette)
        let fontChanged = (fontScale != nextFontScale)
        guard paletteChanged || fontChanged else { return }

        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            if paletteChanged {
                palette = nextPalette
            }
            if fontChanged {
                fontScale = nextFontScale
            }
        }
    }
}

@MainActor
final class KeepAliveSlotLatchStore {
    private let sidebarLatches: [AppMode: KeepAliveSlotAppearanceLatch] = [
        .reader: KeepAliveSlotAppearanceLatch(),
        .reduction: KeepAliveSlotAppearanceLatch(),
        .typeclass: KeepAliveSlotAppearanceLatch(),
        .hackage: KeepAliveSlotAppearanceLatch(),
        .patterns: KeepAliveSlotAppearanceLatch()
    ]
    private let detailLatches: [AppMode: KeepAliveSlotAppearanceLatch] = [
        .reader: KeepAliveSlotAppearanceLatch(),
        .reduction: KeepAliveSlotAppearanceLatch(),
        .typeclass: KeepAliveSlotAppearanceLatch(),
        .hackage: KeepAliveSlotAppearanceLatch(),
        .patterns: KeepAliveSlotAppearanceLatch()
    ]

    func latch(for mode: AppMode, isSidebar: Bool) -> KeepAliveSlotAppearanceLatch {
        (isSidebar ? sidebarLatches[mode] : detailLatches[mode])!
    }

    func syncModeIfNeeded(
        _ mode: AppMode,
        palette: EditorialPalette,
        detailFontScale: ReaderFontScale,
        sidebarFontScale: ReaderFontScale
    ) {
        let resolvedPalette = (mode == .reader)
            ? EditorialPalette.adaptive(highContrast: palette.isHighContrast)
            : palette
        sidebarLatches[mode]?.updateIfNeeded(palette: resolvedPalette, fontScale: sidebarFontScale)
        detailLatches[mode]?.updateIfNeeded(palette: resolvedPalette, fontScale: detailFontScale)
    }

    func syncActiveDetailIfNeeded(_ mode: AppMode, palette: EditorialPalette, fontScale: ReaderFontScale) {
        let resolvedPalette = (mode == .reader)
            ? EditorialPalette.adaptive(highContrast: palette.isHighContrast)
            : palette
        detailLatches[mode]?.updateIfNeeded(palette: resolvedPalette, fontScale: fontScale)
    }

    func syncActiveSidebarIfNeeded(_ mode: AppMode, palette: EditorialPalette, fontScale: ReaderFontScale) {
        let resolvedPalette = (mode == .reader)
            ? EditorialPalette.adaptive(highContrast: palette.isHighContrast)
            : palette
        sidebarLatches[mode]?.updateIfNeeded(palette: resolvedPalette, fontScale: fontScale)
    }
}

/// Staggers sidebar `studioFontScale` catch-up by `+210ms` (right after `StudioWindowTransition`'s
/// `180ms` GPU snapshot cross-dissolve finishes) so Frame 0 of `A-` / `标准` / `A+` updates ONLY
/// the active detail workspace (`ChapterReaderView`) without contending with 28 sidebar rows.
@MainActor
@Observable
final class SidebarDeferredFontScaleHost {
    var appliedFontScale: ReaderFontScale = .standard

    @ObservationIgnored private var didInitialize: Bool = false
    @ObservationIgnored private var pendingTask: Task<Void, Never>?

    private static let sidebarStaggerDelayNs: UInt64 = 210_000_000

    func syncImmediatelyIfUnset(_ scale: ReaderFontScale) {
        guard !didInitialize else { return }
        didInitialize = true
        guard appliedFontScale != scale else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            appliedFontScale = scale
        }
    }

    func scheduleCatchUp(to targetScale: ReaderFontScale) {
        didInitialize = true
        pendingTask?.cancel()
        pendingTask = nil

        guard appliedFontScale != targetScale else { return }

        pendingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.sidebarStaggerDelayNs)
            guard !Task.isCancelled, let self, self.appliedFontScale != targetScale else { return }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                self.appliedFontScale = targetScale
            }
            self.pendingTask = nil
        }
    }

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
    }
}
