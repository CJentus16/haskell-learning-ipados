import SwiftUI

#if canImport(Lottie)
import Lottie
#endif

// MARK: - Playback Mode

public enum LottieLoopMode: String, CaseIterable, Sendable {
    case loop
    case playOnce
    case pingPong
}

// MARK: - Native SwiftUI ProMotion Lottie Player View

/// Zero-dependency native SwiftUI Lottie player backed by `TimelineView` + `Canvas`.
/// Supports ProMotion 60/120Hz playback, cubic-bezier keyframe interpolation, trim paths,
/// Paper/Ink theme color remapping, external progress scrubbing, and `accessibilityReduceMotion`.
public struct LottieAnimationView: View {
    public let name: String
    public let loopMode: LottieLoopMode
    public let speed: Double
    public let isPlaying: Bool
    public let isDarkTheme: Bool
    private let externalProgress: Binding<Double>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var animationData: LottieAnimationData?
    @State private var anchorDate: Date = Date()
    @State private var anchorProgress: Double = 0.0
    @State private var isUserControlledProgress: Bool = false

    public init(
        name: String,
        loopMode: LottieLoopMode = .loop,
        speed: Double = 1.0,
        isPlaying: Bool = true,
        isDarkTheme: Bool = false,
        progress: Binding<Double>? = nil
    ) {
        self.name = name
        self.loopMode = loopMode
        self.speed = speed
        self.isPlaying = isPlaying
        self.isDarkTheme = isDarkTheme
        self.externalProgress = progress
    }

    private var effectivePlaying: Bool {
        if reduceMotion {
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
                TimelineView(.animation(paused: !effectivePlaying)) { timeline in
                    let currentProgress = resolvedProgress(at: timeline.date, data: data)
                    let currentFrame = data.inPoint + currentProgress * data.totalFrames

                    Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                        LottieEvaluator.render(
                            animation: data,
                            at: currentFrame,
                            in: &context,
                            size: size,
                            isDarkTheme: isDarkTheme
                        )
                    }
                    .onChange(of: timeline.date) { _, newDate in
                        guard effectivePlaying else { return }
                        let updated = resolvedProgress(at: newDate, data: data)
                        if let binding = externalProgress, abs(binding.wrappedValue - updated) > 0.002 {
                            binding.wrappedValue = updated
                        }
                        if loopMode == .playOnce && updated >= 1.0 {
                            anchorProgress = 1.0
                            anchorDate = newDate
                        }
                    }
                }
            } else {
                Color.clear
            }
        }
        .onAppear {
            loadAnimationIfNeeded()
        }
        .onChange(of: name) { _, _ in
            animationData = LottieCache.shared.animation(named: name)
            anchorDate = Date()
            anchorProgress = externalProgress?.wrappedValue ?? 0.0
        }
        .onChange(of: isPlaying) { oldVal, newVal in
            guard let data = animationData else { return }
            let now = Date()
            if oldVal && !newVal {
                anchorProgress = resolvedProgress(at: now, data: data)
                anchorDate = now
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

    private func loadAnimationIfNeeded() {
        if animationData == nil {
            animationData = LottieCache.shared.animation(named: name)
            anchorDate = Date()
            if let ext = externalProgress?.wrappedValue {
                anchorProgress = min(max(ext, 0.0), 1.0)
            } else {
                anchorProgress = 0.0
            }
        }
    }

    private func resolvedProgress(at date: Date, data: LottieAnimationData) -> Double {
        if reduceMotion {
            if let ext = externalProgress?.wrappedValue, isUserControlledProgress {
                return min(max(ext, 0.0), 1.0)
            }
            return Self.representativeStaticProgress(for: name, loopMode: loopMode)
        }

        if !effectivePlaying {
            if let ext = externalProgress?.wrappedValue {
                return min(max(ext, 0.0), 1.0)
            }
            return min(max(anchorProgress, 0.0), 1.0)
        }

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

    /// Selects a crisp, pedagogically meaningful mid-frame when Reduce Motion is active.
    private static func representativeStaticProgress(for name: String, loopMode: LottieLoopMode) -> Double {
        if loopMode == .playOnce || name.contains("seal") {
            return 1.0
        }
        switch name {
        case "lambda_masthead_pulse":
            return 0.36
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

/// Full editorial motion plate designed for iPadOS 17.0+ with Play/Pause, timeline scrubber,
/// frame stepping, speed pill (`0.5x` / `1x` / `1.5x`), pointer hover effects, and VoiceOver support.
public struct LottieInteractivePlateView: View {
    public let name: String
    public let title: String
    public let subtitle: String
    public let concepts: [String]
    public let isDarkTheme: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var isPlaying: Bool = true
    @State private var progress: Double = 0.0
    @State private var speedIndex: Int = 1
    @State private var wasPlayingBeforeScrub: Bool = false
    @State private var animationMeta: LottieAnimationData?

    private static let speedOptions: [Double] = [0.5, 1.0, 1.5]

    public init(
        name: String,
        title: String,
        subtitle: String,
        concepts: [String] = [],
        isDarkTheme: Bool = false
    ) {
        self.name = name
        self.title = title
        self.subtitle = subtitle
        self.concepts = concepts
        self.isDarkTheme = isDarkTheme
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

    // Calibrated Editorial Monograph colors (self-contained so LottieEngine has zero external coupling)
    private var folioBackground: Color {
        isDarkTheme ? Color(.sRGB, red: 0.110, green: 0.118, blue: 0.137, opacity: 1)
                    : Color(.sRGB, red: 0.988, green: 0.984, blue: 0.973, opacity: 1)
    }

    private var linenSurface: Color {
        isDarkTheme ? Color(.sRGB, red: 0.141, green: 0.153, blue: 0.180, opacity: 1)
                    : Color(.sRGB, red: 0.929, green: 0.910, blue: 0.867, opacity: 1)
    }

    private var primaryInk: Color {
        isDarkTheme ? Color(.sRGB, red: 0.925, green: 0.918, blue: 0.894, opacity: 1)
                    : Color(.sRGB, red: 0.102, green: 0.106, blue: 0.118, opacity: 1)
    }

    private var secondaryInk: Color {
        isDarkTheme ? Color(.sRGB, red: 0.663, green: 0.682, blue: 0.722, opacity: 1)
                    : Color(.sRGB, red: 0.306, green: 0.325, blue: 0.369, opacity: 1)
    }

    private var accentColor: Color {
        isDarkTheme ? Color(.sRGB, red: 0.361, green: 0.663, blue: 0.612, opacity: 1)
                    : Color(.sRGB, red: 0.118, green: 0.353, blue: 0.314, opacity: 1)
    }

    private var hairlineColor: Color {
        let baseOpacity = colorSchemeContrast == .increased ? 1.0 : 0.75
        return isDarkTheme
            ? Color(.sRGB, red: 0.24, green: 0.26, blue: 0.31, opacity: baseOpacity)
            : Color(.sRGB, red: 0.82, green: 0.80, blue: 0.75, opacity: baseOpacity)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(primaryInk)

                    Text(subtitle)
                        .font(.system(.subheadline, design: .default))
                        .foregroundStyle(secondaryInk)
                }

                Spacer(minLength: 8)

                Text(currentFrameDisplay)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(secondaryInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(linenSurface, in: Capsule())
                    .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
                    .accessibilityLabel("当前帧 \(currentFrameDisplay)")
            }

            // Lottie Canvas Stage
            ZStack(alignment: .bottomTrailing) {
                LottieAnimationView(
                    name: name,
                    loopMode: loopMode,
                    speed: currentSpeed,
                    isPlaying: isPlaying,
                    isDarkTheme: isDarkTheme,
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
                        .font(.system(.caption2, design: .default))
                        .foregroundStyle(secondaryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(folioBackground.opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
                        .padding(10)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(hairlineColor, lineWidth: 1)
            )

            // Playback & Scrubbing Controls
            HStack(spacing: 10) {
                Button(action: togglePlayback) {
                    Image(systemName: isPlaying && !reduceMotion ? "pause.fill" : "play.fill")
                        .font(.system(.callout, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(folioBackground)
                        .background(accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(isPlaying ? "暂停动效" : "播放动效")

                Button(action: { stepFrame(delta: -12) }) {
                    Image(systemName: "backward.frame.fill")
                        .font(.system(.subheadline, weight: .medium))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(primaryInk)
                        .background(linenSurface, in: Circle())
                        .overlay(Circle().strokeBorder(hairlineColor, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("后退步进")

                Button(action: { stepFrame(delta: 12) }) {
                    Image(systemName: "forward.frame.fill")
                        .font(.system(.subheadline, weight: .medium))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(primaryInk)
                        .background(linenSurface, in: Circle())
                        .overlay(Circle().strokeBorder(hairlineColor, lineWidth: 1))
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
                .tint(accentColor)
                .accessibilityLabel("动效时间轴进度")
                .accessibilityValue("\(Int((progress * 100).rounded()))%")

                Button(action: cycleSpeed) {
                    Text(speedLabel)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(linenSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(accentColor.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("播放倍速 \(speedLabel)")
                .accessibilityHint("轻点切换 0.5 倍、1 倍或 1.5 倍速度")
            }

            // Concept Tags
            if !concepts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(concepts, id: \.self) { concept in
                            Text(concept)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(secondaryInk)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(linenSurface, in: Capsule())
                                .overlay(Capsule().strokeBorder(hairlineColor, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(folioBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(hairlineColor, lineWidth: 1)
        )
        .onAppear {
            animationMeta = LottieCache.shared.animation(named: name)
            if reduceMotion {
                isPlaying = false
                progress = loopMode == .playOnce ? 1.0 : 0.56
            }
        }
        .onChange(of: name) { _, newName in
            animationMeta = LottieCache.shared.animation(named: newName)
            progress = 0.0
        }
        .accessibilityElement(children: .contain)
    }

    private func togglePlayback() {
        if loopMode == .playOnce && progress >= 0.995 {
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

// MARK: - Optional Third-Party Lottie SPM Hook

public enum LottieEngineBackend: Sendable {
    /// True if Airbnb's `lottie-ios` Swift package is linked into the target.
    /// The app defaults to its zero-dependency native SwiftUI engine (`LottieAnimationView`).
    public static var isThirdPartyLottieLinked: Bool {
        #if canImport(Lottie)
        return true
        #else
        return false
        #endif
    }
}
