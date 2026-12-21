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
///   off-tab (`isWorkspaceActive == false`), or app backgrounded (`scenePhase != .active`).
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
    private let externalProgress: Binding<Double>?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive

    @State private var animationData: LottieAnimationData?
    @State private var loadedName: String = ""
    @State private var anchorDate: Date = Date()
    @State private var anchorProgress: Double = 0.0
    @State private var isVisible: Bool = false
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
        self.externalProgress = progress
        if let cached = LottieCache.shared.cachedAnimation(named: name) {
            _animationData = State(initialValue: cached)
            _loadedName = State(initialValue: name)
        }
    }

    private var resolvedDarkTheme: Bool {
        isDarkThemeOverride ?? palette.isDark
    }

    private var isStaticBrandAsset: Bool {
        name == "lambda_masthead_pulse"
    }

    private var needsTimelineSync: Bool {
        externalProgress != nil || loopMode == .playOnce
    }

    private var effectivePlaying: Bool {
        if reduceMotion || isStaticBrandAsset || !isVisible || !isWorkspaceActive || scenePhase != .active {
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
        Group {
            if let data = animationData {
                if effectivePlaying {
                    let frameInterval = 1.0 / targetFPS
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
                                    isDarkTheme: resolvedDarkTheme
                                )
                            }
                            .onChange(of: timeline.date) { _, newDate in
                                guard effectivePlaying else { return }
                                let updated = resolvedProgress(at: newDate, data: data)
                                if let binding = externalProgress,
                                   abs(updated - lastSyncedProgress) >= 0.025 || (loopMode == .playOnce && updated >= 1.0) {
                                    lastSyncedProgress = updated
                                    binding.wrappedValue = updated
                                }
                                if loopMode == .playOnce && updated >= 1.0 {
                                    anchorProgress = 1.0
                                    anchorDate = newDate
                                }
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
                                    isDarkTheme: resolvedDarkTheme
                                )
                            }
                        }
                    }
                } else {
                    let staticProgress = resolvedStaticProgress()
                    let staticFrame = data.inPoint + staticProgress * data.totalFrames

                    Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                        LottieEvaluator.render(
                            animation: data,
                            at: staticFrame,
                            in: &context,
                            size: size,
                            isDarkTheme: resolvedDarkTheme
                        )
                    }
                }
            } else {
                Color.clear
            }
        }
        .onAppear {
            isVisible = true
            anchorDate = Date()
            if let ext = externalProgress?.wrappedValue {
                anchorProgress = min(max(ext, 0.0), 1.0)
            } else if !isPlaying || isStaticBrandAsset || reduceMotion {
                anchorProgress = Self.representativeStaticProgress(for: name, loopMode: loopMode)
            }
        }
        .onDisappear {
            if let data = animationData, effectivePlaying {
                anchorProgress = resolvedProgress(at: Date(), data: data)
            }
            isVisible = false
        }
        .task(id: name) {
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
            if let ext = externalProgress?.wrappedValue {
                anchorProgress = min(max(ext, 0.0), 1.0)
            } else {
                anchorProgress = (!isPlaying || isStaticBrandAsset || reduceMotion)
                    ? Self.representativeStaticProgress(for: name, loopMode: loopMode)
                    : 0.0
            }
        }
        .onChange(of: isPlaying) { oldVal, newVal in
            guard let data = animationData else { return }
            let now = Date()
            if oldVal && !newVal {
                anchorProgress = resolvedProgress(at: now, data: data)
                anchorDate = now
                lastSyncedProgress = anchorProgress
                externalProgress?.wrappedValue = anchorProgress
            } else if !oldVal && newVal {
                if let ext = externalProgress?.wrappedValue {
                    anchorProgress = ext
                }
                if loopMode == .playOnce && anchorProgress >= 0.995 {
                    anchorProgress = 0.0
                    externalProgress?.wrappedValue = 0.0
                }
                anchorDate = now
                lastSyncedProgress = anchorProgress
            }
        }
        .onChange(of: speed) { _, _ in
            guard let data = animationData else { return }
            let now = Date()
            if effectivePlaying {
                anchorProgress = resolvedProgress(at: now, data: data)
                anchorDate = now
            }
        }
        .onChange(of: externalProgress?.wrappedValue ?? -1.0) { _, newVal in
            guard newVal >= 0.0, !effectivePlaying else { return }
            anchorProgress = min(max(newVal, 0.0), 1.0)
            anchorDate = Date()
            isUserControlledProgress = true
        }
    }

    private func resolvedStaticProgress() -> Double {
        if reduceMotion || isStaticBrandAsset {
            if let ext = externalProgress?.wrappedValue, isUserControlledProgress {
                return min(max(ext, 0.0), 1.0)
            }
            return Self.representativeStaticProgress(for: name, loopMode: loopMode)
        }
        if let ext = externalProgress?.wrappedValue {
            return min(max(ext, 0.0), 1.0)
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

// MARK: - Editorial Interactive Lottie Plate Card

/// Full editorial motion plate for iPadOS 17.0+ with Play/Pause, timeline scrubber,
/// frame stepping, speed pill (`0.5x` / `1x` / `1.5x`), and zero idle CPU usage
/// (starts on a crisp keyframe until the user taps Play, and auto-pauses offscreen).
public struct LottieInteractivePlateView: View {
    public let name: String
    public let title: String
    public let subtitle: String
    public let concepts: [String]
    public let isDarkThemeOverride: Bool?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive

    @State private var isPlaying: Bool = false
    @State private var progress: Double = 0.56
    @State private var speedIndex: Int = 1
    @State private var wasPlayingBeforeScrub: Bool = false
    @State private var animationMeta: LottieAnimationData?

    private static let speedOptions: [Double] = [0.5, 1.0, 1.5]

    public init(
        name: String,
        title: String,
        subtitle: String,
        concepts: [String] = [],
        isDarkTheme: Bool? = nil
    ) {
        self.name = name
        self.title = title
        self.subtitle = subtitle
        self.concepts = concepts
        self.isDarkThemeOverride = isDarkTheme
        let initialLoop: LottieLoopMode = name.contains("seal") ? .playOnce : .loop
        _progress = State(initialValue: LottieAnimationView.representativeStaticProgress(for: name, loopMode: initialLoop))
        if let cached = LottieCache.shared.cachedAnimation(named: name) {
            _animationMeta = State(initialValue: cached)
        }
    }

    private var resolvedDarkTheme: Bool {
        isDarkThemeOverride ?? palette.isDark
    }

    private var currentSpeed: Double {
        Self.speedOptions[speedIndex % Self.speedOptions.count]
    }

    private var speedLabel: String {
        switch currentSpeed {
        case 0.5: return "0.5×"
        case 1.5: return "1.5×"
        default: return "1×"
        }
    }

    private var loopMode: LottieLoopMode {
        name.contains("seal") ? .playOnce : .loop
    }

    private var aspectRatio: CGFloat {
        guard let meta = animationMeta, meta.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(meta.width / meta.height)
    }

    private var currentFrameDisplay: String {
        let total = Int((animationMeta?.totalFrames ?? 240).rounded())
        let current = Int((progress * Double(total)).rounded())
        return String(format: "%03d / %03d", min(current, total), total)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(EditorialFonts.scaled(17, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Text(subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 8)

                Text(currentFrameDisplay)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.linen, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                    .accessibilityLabel("当前帧 \(currentFrameDisplay)")
            }

            // Lottie Canvas Stage
            ZStack(alignment: .bottomTrailing) {
                LottieAnimationView(
                    name: name,
                    loopMode: loopMode,
                    speed: currentSpeed,
                    isPlaying: isPlaying,
                    isDarkTheme: resolvedDarkTheme,
                    progress: $progress
                )
                .aspectRatio(aspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 170, maxHeight: 340)
                .contentShape(Rectangle())
                .onTapGesture {
                    togglePlayback()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(title) 交互动效图板")
                .accessibilityValue(subtitle)
                .accessibilityHint(isPlaying ? "轻点以暂停动效" : "轻点以播放动效")

                if reduceMotion {
                    Label("减弱动态效果 · 可拖动进度条步进", systemImage: "hand.draw")
                        .font(EditorialFonts.scaled(11.5, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.folio.opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .padding(10)
                } else if !isPlaying {
                    Label("轻点播放动效", systemImage: "play.fill")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.folio.opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.accent.opacity(0.32), lineWidth: 0.75))
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )

            // Playback & Scrubbing Controls
            HStack(spacing: 10) {
                Button(action: togglePlayback) {
                    Image(systemName: isPlaying && !reduceMotion ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(palette.accentForeground)
                        .background(palette.accent, in: Circle())
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(isPlaying ? "暂停动效" : "播放动效")

                Button(action: { stepFrame(delta: -12) }) {
                    Image(systemName: "backward.frame.fill")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(palette.ink)
                        .background(palette.linen, in: Circle())
                        .overlay(Circle().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("后退步进")

                Button(action: { stepFrame(delta: 12) }) {
                    Image(systemName: "forward.frame.fill")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(palette.ink)
                        .background(palette.linen, in: Circle())
                        .overlay(Circle().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("前进步进")

                Slider(
                    value: $progress,
                    in: 0.0...1.0,
                    onEditingChanged: { editing in
                        if editing {
                            wasPlayingBeforeScrub = isPlaying
                            isPlaying = false
                        } else if wasPlayingBeforeScrub && !reduceMotion {
                            isPlaying = true
                        }
                    }
                )
                .tint(palette.accent)
                .accessibilityLabel("动效时间轴进度")
                .accessibilityValue("\(Int((progress * 100).rounded()))%")

                Button(action: cycleSpeed) {
                    Text(speedLabel)
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(palette.accentTint, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("播放倍速 \(speedLabel)")
                .accessibilityHint("轻点切换 0.5 倍、1 倍或 1.5 倍速度")
            }

            // Concept Tags
            if !concepts.isEmpty {
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    ForEach(concepts, id: \.self) { concept in
                        Text(concept)
                            .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(palette.linen, in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .task(id: name) {
            if let cached = LottieCache.shared.cachedAnimation(named: name) {
                animationMeta = cached
            } else {
                animationMeta = await LottieCache.shared.animationAsync(named: name)
            }
            isPlaying = false
            progress = LottieAnimationView.representativeStaticProgress(for: name, loopMode: loopMode)
        }
        .onDisappear {
            isPlaying = false
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active {
                isPlaying = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                isPlaying = false
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func togglePlayback() {
        guard !reduceMotion, name != "lambda_masthead_pulse" else { return }
        if !isPlaying && (loopMode == .playOnce && progress >= 0.995) {
            progress = 0.0
        }
        isPlaying.toggle()
    }

    private func stepFrame(delta: Double) {
        isPlaying = false
        let total = max(1.0, animationMeta?.totalFrames ?? 240.0)
        let next = progress + (delta / total)
        if loopMode == .playOnce {
            progress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            progress = wrapped
        }
    }

    private func cycleSpeed() {
        speedIndex = (speedIndex + 1) % Self.speedOptions.count
    }
}

// MARK: - Bespoke Editorial Lottie Loading Component (Zero Spinning Rings)

/// Minimal Swiss-Japanese calligraphic `λ` stroke-draw loading view powered by `chapter_loading_lambda.json`.
/// - Runs at butter-smooth 60fps via `LottieAnimationView` with zero per-frame state sync.
/// - Immediately stops its `TimelineView` on `.onDisappear` (0 background wakeups).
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
