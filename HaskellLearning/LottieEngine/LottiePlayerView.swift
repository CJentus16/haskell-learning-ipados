import SwiftUI

// MARK: - Playback Mode

public enum LottieLoopMode: String, CaseIterable, Sendable {
    case loop
    case playOnce
    case pingPong
}

// MARK: - Lightweight Native SwiftUI Lottie Player View

/// Zero-dependency native SwiftUI Lottie player backed by `Canvas`.
/// Performance guarantees for iPadOS:
/// - Mounts ZERO `TimelineView` when static/paused (0 idle CPU/GPU wakeups).
/// - Automatically pauses & tears down `TimelineView` immediately when invisible (`.onDisappear`),
///   off-tab (`WorkspaceActiveModeGuard` via `owningWorkspaceMode`), or app backgrounded (`scenePhase != .active`).
/// - Defaults to 30fps for complex diagram plates and supports 60fps (`targetFPS: 60`) for crisp lightweight loaders.
/// - Skips per-frame `.onChange` state syncing completely when looping with no external progress binding.
/// - Never auto-spins `lambda_masthead_pulse` unless explicitly scrubbed.
public struct LottieAnimationView: View {
    public let name: String
    public let loopMode: LottieLoopMode
    public let speed: Double
    public let isPlaying: Bool
    public let isDarkThemeOverride: Bool?
    public let targetFPS: Double
    private let hasExternalProgress: Bool
    @Binding private var externalProgress: Double

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.owningWorkspaceMode) private var owningWorkspaceMode

    @State private var animationData: LottieAnimationData?
    @State private var loadedName: String
    @State private var anchorDate: Date = Date()
    @State private var anchorProgress: Double = 0.0
    @State private var isVisible: Bool = false
    @State private var isOwningModeActive: Bool = true
    @State private var isUserControlledProgress: Bool = false
    @State private var lastSyncedProgress: Double = -1.0

    public init(
        name: String,
        loopMode: LottieLoopMode = .loop,
        speed: Double = 1.0,
        isPlaying: Bool = false,
        isDarkTheme: Bool? = nil,
        targetFPS: Double = 30.0,
        progress: Binding<Double>? = nil
    ) {
        self.name = name
        self.loopMode = loopMode
        self.speed = speed
        self.isPlaying = isPlaying
        self.isDarkThemeOverride = isDarkTheme
        self.targetFPS = max(15.0, min(60.0, targetFPS))
        if let progress {
            self.hasExternalProgress = true
            self._externalProgress = progress
        } else {
            self.hasExternalProgress = false
            self._externalProgress = .constant(-1.0)
        }
        let cached = LottieCache.shared.cachedAnimation(named: name)
        _animationData = State(initialValue: cached)
        _loadedName = State(initialValue: cached != nil ? name : "")
    }

    private var resolvedDarkTheme: Bool {
        isDarkThemeOverride ?? palette.isDark
    }

    private var isStaticBrandAsset: Bool {
        name == "lambda_masthead_pulse"
    }

    private var needsTimelineSync: Bool {
        hasExternalProgress || loopMode == .playOnce
    }

    private var effectivePlaying: Bool {
        if reduceMotion || isStaticBrandAsset || !isVisible || !isOwningModeActive || scenePhase != .active {
            return false
        }
        guard isPlaying, let data = animationData, data.duration > 0 else {
            return false
        }
        if loopMode == .playOnce && anchorProgress >= 1.0 {
            return false
        }
        return true
    }

    public var body: some View {
        canvasLayer
            .background { workspaceModeGuard }
            .onAppear {
                handleAppear()
            }
            .onDisappear {
                handleDisappear()
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                handleScenePhaseChange(oldPhase, newPhase)
            }
            .task(id: name) {
                await loadAnimationIfNeeded()
            }
            .onChange(of: isPlaying) { oldVal, newVal in
                handleIsPlayingChange(oldVal, newVal)
            }
            .onChange(of: speed) { _, _ in
                handleSpeedChange()
            }
            .onChange(of: hasExternalProgress ? externalProgress : -1.0) { _, newVal in
                handleExternalProgressChange(newVal)
            }
    }

    @ViewBuilder
    private var canvasLayer: some View {
        Group {
            if let data = animationData {
                if effectivePlaying {
                    timelineDriver(for: data)
                } else {
                    staticCanvas(for: data)
                }
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder
    private func timelineDriver(for data: LottieAnimationData) -> some View {
        let frameInterval = 1.0 / targetFPS
        let isDark = resolvedDarkTheme
        if needsTimelineSync {
            TimelineView(.animation(minimumInterval: frameInterval, paused: false)) { timeline in
                let currentProgress = resolvedProgress(at: timeline.date, data: data)
                let currentFrame = data.inPoint + currentProgress * data.totalFrames

                Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: true) { context, size in
                    LottieEvaluator.render(
                        animation: data,
                        at: currentFrame,
                        in: &context,
                        size: size,
                        isDarkTheme: isDark
                    )
                }
                .onChange(of: timeline.date) { _, newDate in
                    syncTimelineDate(newDate, data: data)
                }
            }
        } else {
            // Zero-overhead looping fast path: pure Canvas rendering with ZERO per-frame state sync
            TimelineView(.animation(minimumInterval: frameInterval, paused: false)) { timeline in
                let currentProgress = resolvedProgress(at: timeline.date, data: data)
                let currentFrame = data.inPoint + currentProgress * data.totalFrames

                Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: true) { context, size in
                    LottieEvaluator.render(
                        animation: data,
                        at: currentFrame,
                        in: &context,
                        size: size,
                        isDarkTheme: isDark
                    )
                }
            }
        }
    }

    private func staticCanvas(for data: LottieAnimationData) -> some View {
        let staticProgress = resolvedStaticProgress()
        let staticFrame = data.inPoint + staticProgress * data.totalFrames
        let assetKey = loadedName.isEmpty ? name : loadedName

        return StaticLottieCanvas(
            assetKey: assetKey,
            data: data,
            frame: staticFrame,
            isDarkTheme: resolvedDarkTheme
        )
        .equatable()
    }

    @ViewBuilder
    private var workspaceModeGuard: some View {
        if isPlaying && owningWorkspaceMode != nil {
            if isOwningModeActive {
                WorkspaceActiveModeGuard(owningMode: owningWorkspaceMode) {
                    if let data = animationData, effectivePlaying {
                        anchorProgress = resolvedProgress(at: Date(), data: data)
                        anchorDate = Date()
                    }
                    isOwningModeActive = false
                }
            } else {
                LottieWorkspaceResumeGuard(owningMode: owningWorkspaceMode) {
                    anchorDate = Date()
                    isOwningModeActive = true
                }
            }
        }
    }

    private func syncTimelineDate(_ newDate: Date, data: LottieAnimationData) {
        guard effectivePlaying else { return }
        let updated = resolvedProgress(at: newDate, data: data)
        if hasExternalProgress,
           abs(updated - lastSyncedProgress) >= 0.025 || (loopMode == .playOnce && updated >= 1.0) {
            lastSyncedProgress = updated
            externalProgress = updated
        }
        if loopMode == .playOnce && updated >= 1.0 {
            anchorProgress = 1.0
            anchorDate = newDate
        }
    }

    private func handleAppear() {
        isVisible = true
        anchorDate = Date()
        if hasExternalProgress {
            anchorProgress = min(max(externalProgress, 0.0), 1.0)
        } else if !isPlaying || isStaticBrandAsset || reduceMotion {
            anchorProgress = Self.representativeStaticProgress(for: name, loopMode: loopMode)
        }
    }

    private func handleDisappear() {
        if let data = animationData, effectivePlaying {
            anchorProgress = resolvedProgress(at: Date(), data: data)
        }
        isVisible = false
    }

    private func handleScenePhaseChange(_ oldPhase: ScenePhase, _ newPhase: ScenePhase) {
        guard let data = animationData else { return }
        let now = Date()
        if oldPhase == .active && newPhase != .active {
            if isPlaying && isVisible && isOwningModeActive && !reduceMotion && !isStaticBrandAsset {
                anchorProgress = resolvedProgress(at: now, data: data)
            }
            anchorDate = now
        } else if oldPhase != .active && newPhase == .active {
            anchorDate = now
        }
    }

    private func loadAnimationIfNeeded() async {
        if loadedName == name, animationData != nil {
            return
        }
        if let cached = LottieCache.shared.cachedAnimation(named: name) {
            animationData = cached
        } else {
            animationData = await LottieCache.shared.animationAsync(named: name)
        }
        loadedName = name
        anchorDate = Date()
        lastSyncedProgress = -1.0
        if hasExternalProgress {
            anchorProgress = min(max(externalProgress, 0.0), 1.0)
        } else {
            anchorProgress = (!isPlaying || isStaticBrandAsset || reduceMotion)
                ? Self.representativeStaticProgress(for: name, loopMode: loopMode)
                : 0.0
        }
    }

    private func handleIsPlayingChange(_ oldVal: Bool, _ newVal: Bool) {
        if !newVal {
            isOwningModeActive = true
        }
        guard let data = animationData else { return }
        let now = Date()
        if oldVal && !newVal {
            anchorProgress = resolvedProgress(at: now, data: data)
            anchorDate = now
            lastSyncedProgress = anchorProgress
            if hasExternalProgress {
                externalProgress = anchorProgress
            }
        } else if !oldVal && newVal {
            if hasExternalProgress {
                anchorProgress = externalProgress
            }
            if loopMode == .playOnce && anchorProgress >= 0.995 {
                anchorProgress = 0.0
                if hasExternalProgress {
                    externalProgress = 0.0
                }
            }
            anchorDate = now
            lastSyncedProgress = anchorProgress
        }
    }

    private func handleSpeedChange() {
        guard let data = animationData else { return }
        let now = Date()
        if effectivePlaying {
            anchorProgress = resolvedProgress(at: now, data: data)
            anchorDate = now
        }
    }

    private func handleExternalProgressChange(_ newVal: Double) {
        guard newVal >= 0.0, !effectivePlaying else { return }
        anchorProgress = min(max(newVal, 0.0), 1.0)
        anchorDate = Date()
        isUserControlledProgress = true
    }

    private func resolvedStaticProgress() -> Double {
        if reduceMotion || isStaticBrandAsset {
            if hasExternalProgress, isUserControlledProgress {
                return min(max(externalProgress, 0.0), 1.0)
            }
            return Self.representativeStaticProgress(for: name, loopMode: loopMode)
        }
        if hasExternalProgress {
            return min(max(externalProgress, 0.0), 1.0)
        }
        return min(max(anchorProgress, 0.0), 1.0)
    }

    private func resolvedProgress(at date: Date, data: LottieAnimationData) -> Double {
        let elapsed = max(0.0, date.timeIntervalSince(anchorDate))
        let deltaCycles = (elapsed * max(0.05, speed)) / max(0.05, data.duration)
        let raw = anchorProgress + deltaCycles

        switch loopMode {
        case .loop:
            let wrapped = raw.truncatingRemainder(dividingBy: 1.0)
            return wrapped < 0.0 ? wrapped + 1.0 : wrapped

        case .playOnce:
            return min(1.0, max(0.0, raw))

        case .pingPong:
            let cycle = raw.truncatingRemainder(dividingBy: 2.0)
            let norm = cycle < 0.0 ? cycle + 2.0 : cycle
            return norm <= 1.0 ? norm : (2.0 - norm)
        }
    }

    /// Selects a crisp, pedagogically meaningful keyframe for static display.
    public static func representativeStaticProgress(for name: String, loopMode: LottieLoopMode = .loop) -> Double {
        if loopMode == .playOnce || name.contains("seal") {
            return 1.0
        }
        switch name {
        case "lambda_masthead_pulse":
            return 0.36
        case "chapter_loading_lambda":
            return 0.52
        case "fold_reduction_flow":
            return 0.68
        case "functor_applicative_monad":
            return 0.56
        case "lazy_thunk_sharing":
            return 0.64
        case "zipper_tree_focus":
            return 0.52
        case "typeclass_constellation":
            return 0.60
        default:
            return 0.50
        }
    }
}

// MARK: - Equatable Async Static Canvas Leaf (0ms Main-Thread Redraw & 0% Idle CPU)

private struct StaticLottieCanvas: View, Equatable {
    let assetKey: String
    let data: LottieAnimationData
    let frame: Double
    let isDarkTheme: Bool

    static func == (lhs: StaticLottieCanvas, rhs: StaticLottieCanvas) -> Bool {
        lhs.assetKey == rhs.assetKey
            && abs(lhs.frame - rhs.frame) < 1e-4
            && lhs.isDarkTheme == rhs.isDarkTheme
    }

    var body: some View {
        Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: true) { context, size in
            LottieEvaluator.render(
                animation: data,
                at: frame,
                in: &context,
                size: size,
                isDarkTheme: isDarkTheme
            )
        }
    }
}

// MARK: - Isolated Active-Tab Resume Leaf (Mounted Only While Paused Off-Tab)

private struct LottieWorkspaceResumeGuard: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    let owningMode: AppMode?
    let onBecameActive: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                fireIfActive(currentMode: store?.activeMode)
            }
            .onChange(of: store?.activeMode) { _, newMode in
                fireIfActive(currentMode: newMode)
            }
    }

    private func fireIfActive(currentMode: AppMode?) {
        guard let owningMode, let currentMode, currentMode == owningMode else { return }
        onBecameActive()
    }
}

// MARK: - Bespoke Editorial Lottie Loading Component (Zero Spinning Rings)

/// Minimal Swiss-Japanese calligraphic `λ` stroke-draw loading view powered by `chapter_loading_lambda.json`.
/// - Runs at butter-smooth 60fps via `LottieAnimationView` with zero per-frame state sync.
/// - Immediately stops its `TimelineView` on `.onDisappear`, inactive tab (`owningWorkspaceMode`), or `scenePhase != .active` (0 background wakeups).
/// - Automatically renders a calm static calligraphic keyframe when `accessibilityReduceMotion` is enabled.
/// - Adapts cleanly between `柔白` (Light) and `墨夜` (Dark) palettes with zero spinning rings.
public struct EditorialLottieLoadingView: View {
    public let chapterNumber: String?
    public let title: String
    public let subtitle: String?
    public let glyphSize: CGFloat

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        chapterNumber: String? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        glyphSize: CGFloat = 92
    ) {
        self.chapterNumber = chapterNumber
        if let title {
            self.title = title
        } else if let chapterNumber {
            self.title = "正在排版第 \(chapterNumber) 章…"
        } else {
            self.title = "正在排版精读专著…"
        }
        self.subtitle = subtitle
        self.glyphSize = glyphSize
    }

    public var body: some View {
        VStack(spacing: 14) {
            LottieAnimationView(
                name: "chapter_loading_lambda",
                loopMode: .loop,
                speed: 1.0,
                isPlaying: !reduceMotion,
                isDarkTheme: palette.isDark,
                targetFPS: 60.0
            )
            .frame(width: glyphSize, height: glyphSize)
            .accessibilityHidden(true)

            VStack(spacing: 5) {
                Text(title)
                    .font(EditorialFonts.scaled(14, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(subtitle.map { "\(title)，\($0)" } ?? title)
    }
}

// MARK: - Native Lottie Engine Status

public enum LottieEngineBackend: Sendable {
    public static var isThirdPartyLottieLinked: Bool { false }
}
