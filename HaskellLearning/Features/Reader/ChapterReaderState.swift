import QuartzCore
import SwiftUI
import UIKit

// MARK: - Zero-Overhead Interactive Tap Gate (Prevents Chrome Toggle on Inner SwiftUI Button Taps)

@MainActor
enum ReaderInteractiveTapGate {
    private static var lastHandledUptime: CFTimeInterval = 0

    static func markHandled() {
        lastHandledUptime = CACurrentMediaTime()
    }

    static var wasRecentlyHandled: Bool {
        (CACurrentMediaTime() - lastHandledUptime) < 0.14
    }
}

// MARK: - Immutable Row Action Router & Isolated Scratchpad Refresh Signal

@MainActor
final class ReaderBlockActionRouter {
    var onOpenScratchpad: (Int) -> Void = { _ in }
    var onNavigateChapter: (Int) -> Void = { _ in }
    var onScrollToAnchor: (Int, String) -> Void = { _, _ in }
    var onLookupTypeQuery: (String) -> Void = { _ in }
    var onInspectCodeSymbol: (String, CGRect) -> Bool = { _, _ in false }
    var onScrollStarted: () -> Void = {}

    func openScratchpad(chapterId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onOpenScratchpad(chapterId)
    }

    func navigateChapter(_ targetId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onNavigateChapter(targetId)
    }

    func scrollToAnchor(chapterId: Int, anchorId: String) {
        ReaderInteractiveTapGate.markHandled()
        onScrollToAnchor(chapterId, anchorId)
    }

    func lookupTypeQuery(_ query: String) {
        ReaderInteractiveTapGate.markHandled()
        onLookupTypeQuery(query)
    }

    func inspectCodeSymbol(_ rawToken: String, anchorWindowRect: CGRect) -> Bool {
        onInspectCodeSymbol(rawToken, anchorWindowRect)
    }

    func notifyScrollStarted() {
        onScrollStarted()
    }
}

/// Per-window weak router registry so `MonographCodeSurfaceUIView` taps route to the exact
/// `ChapterReaderView` owning that `UIWindow` (100% isolated across iPadOS Split-View Dual-Window!).
@MainActor
final class ReaderCodeSymbolTapRegistry {
    static let shared = ReaderCodeSymbolTapRegistry()

    private struct WeakEntry {
        weak var router: ReaderBlockActionRouter?
    }

    private var entriesByWindow: [ObjectIdentifier: WeakEntry] = [:]

    func register(router: ReaderBlockActionRouter, for window: UIWindow) {
        entriesByWindow[ObjectIdentifier(window)] = WeakEntry(router: router)
    }

    func unregister(router: ReaderBlockActionRouter, for windowId: ObjectIdentifier) {
        if entriesByWindow[windowId]?.router === router || entriesByWindow[windowId]?.router == nil {
            entriesByWindow.removeValue(forKey: windowId)
        }
    }

    func dispatch(token: String, anchorWindowRect: CGRect, in window: UIWindow?) -> Bool {
        if let window, let router = entriesByWindow[ObjectIdentifier(window)]?.router {
            return router.inspectCodeSymbol(token, anchorWindowRect: anchorWindowRect)
        }
        return false
    }
}

@MainActor
@Observable
final class ReaderScratchpadRefreshSignal {
    var refreshNonce: Int = 0
}

// MARK: - Isolated Scroll State (Zero 60Hz Mutations During Active Scroll)

@MainActor
@Observable
final class ReaderScrollState {
    var progress: Double = 0
    var activeSectionIndex: Int = 0
    /// Updated ONLY on 240ms scroll idle or programmatic jump so `ReaderSectionPersistenceObserver` never wakes mid-scroll!
    var settledSectionIndex: Int = 0
    var isReadingChromeVisible: Bool = true

    func reset() {
        if progress != 0 { progress = 0 }
        if activeSectionIndex != 0 { activeSectionIndex = 0 }
        if settledSectionIndex != 0 { settledSectionIndex = 0 }
        if !isReadingChromeVisible { isReadingChromeVisible = true }
    }

    func prepareForProgrammaticScroll() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func toggleReadingChrome() {
        isReadingChromeVisible.toggle()
    }

    func hideReadingChrome() {
        if isReadingChromeVisible {
            isReadingChromeVisible = false
        }
    }

    /// Pure GPU chrome reveal during upward scroll: flips ONLY `isReadingChromeVisible`
    /// without re-evaluating `AppleBooksReadingFolioLivePill` text or waking persistence observers!
    func showReadingChromeOnly() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncSnapshot(progress next: Double, sectionIndex: Int, showChrome: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if showChrome && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncOnScrollIdle(progress next: Double, sectionIndex: Int, ensureChromeVisible: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
        if ensureChromeVisible && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncIdleMetrics(progress next: Double, sectionIndex: Int) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
    }

    func jumpToSection(index: Int, totalSections: Int, progress nextProgress: Double? = nil) {
        guard totalSections > 0 else { return }
        let clampedIdx = min(max(index, 0), totalSections - 1)
        if activeSectionIndex != clampedIdx {
            activeSectionIndex = clampedIdx
        }
        if settledSectionIndex != clampedIdx {
            settledSectionIndex = clampedIdx
        }
        if let nextProgress {
            let clamped = min(max(nextProgress, 0.0), 1.0)
            if abs(clamped - progress) >= 0.005 {
                progress = clamped
            }
        }
        prepareForProgrammaticScroll()
    }

    static func resolveSectionIndex(
        for progress: Double,
        totalSections: Int,
        sectionFractions: [Double]
    ) -> Int {
        guard totalSections > 0 else { return 0 }
        let maxIdx = totalSections - 1
        if progress <= 0.015 { return 0 }
        if progress >= 0.965 { return maxIdx }
        guard !sectionFractions.isEmpty else { return 0 }
        let target = progress + 0.025
        var lo = 0
        var hi = sectionFractions.count - 1
        var candidate = 0
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if sectionFractions[mid] <= target {
                candidate = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return min(max(candidate, 0), maxIdx)
    }
}

// MARK: - Isolated Section Landing Highlight State (Zero Parent Body Invalidation)

@MainActor
@Observable
final class ReaderSectionHighlightState {
    var highlightedSectionId: String? = nil
    @ObservationIgnored private var pulseTask: Task<Void, Never>?

    /// Defers the landing highlight pulse off the jump commit frame (`+80ms`) so jumps have 0ms highlight overhead!
    func schedulePulse(_ sectionId: String, delayNanoseconds: UInt64 = 80_000_000) {
        pulseTask?.cancel()
        pulseTask = Task { [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard !Task.isCancelled, let self else { return }
            self.highlightedSectionId = sectionId
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard !Task.isCancelled else { return }
            if self.highlightedSectionId == sectionId {
                self.highlightedSectionId = nil
            }
        }
    }

    func reset() {
        pulseTask?.cancel()
        pulseTask = nil
        if highlightedSectionId != nil {
            highlightedSectionId = nil
        }
    }
}

// MARK: - Subtle Warm-Editorial Archival Highlight Palette (Adaptive Dynamic Tokens, Zero `palette.isDark` Branch)

struct ArchivalHighlightStyle: Sendable {
    let wash: Color
    let rail: Color
    let border: Color
    let icon: Color

    static func resolve(for palette: EditorialPalette) -> ArchivalHighlightStyle {
        ArchivalHighlightStyle(
            wash: palette.archivalHighlightWash,
            rail: palette.archivalHighlightRail,
            border: palette.archivalHighlightBorder,
            icon: palette.archivalHighlightIcon
        )
    }
}

/// Plain non-`@Observable` box tracking the most recently rendered chapter content so synchronous warm
/// font-scale cache hits inside `body` never trigger a second `@State preparedContent` relayout pass!
@MainActor
final class ReaderDisplayContentBox {
    var lastDisplayed: PreparedChapterContent? = nil
}

