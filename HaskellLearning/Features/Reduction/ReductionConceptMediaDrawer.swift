import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Serialized Single-Concurrency Video Poster Cache (Max 1 AVAssetImageGenerator on A10X)

private actor ReductionVideoPosterSerializer {
    static let shared = ReductionVideoPosterSerializer()
    private var tailTask: Task<Void, Never>?

    func enqueue<T: Sendable>(_ operation: @escaping @Sendable () async -> T) async -> T {
        let previous = tailTask
        let work = Task<T, Never>(priority: .utility) {
            await previous?.value
            return await operation()
        }
        tailTask = Task<Void, Never>(priority: .utility) {
            _ = await work.value
        }
        return await work.value
    }
}

private enum ReductionVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage> = {
            let c = NSCache<NSString, UIImage>()
            c.countLimit = 12
            return c
        }()
    }

    private static let box = CacheBox()

    static func cachedPoster(for url: URL) -> UIImage? {
        box.cache.object(forKey: url.path as NSString)
    }

    static func generatePoster(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let existing = box.cache.object(forKey: key) {
            return existing
        }

        let generated: UIImage? = await ReductionVideoPosterSerializer.shared.enqueue {
            guard !Task.isCancelled else { return nil }
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 960, height: 540)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

            let durationSeconds: Double
            if let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds.isFinite {
                durationSeconds = max(duration.seconds, 1.0)
            } else {
                durationSeconds = 36.0
            }

            guard !Task.isCancelled else { return nil }
            let sampleSeconds = min(max(durationSeconds * 0.21, 3.0), max(durationSeconds - 1.0, 0.5))
            let targetTime = CMTime(seconds: sampleSeconds, preferredTimescale: 600)

            if let cg = try? await generator.image(at: targetTime).image {
                return UIImage(cgImage: cg)
            }
            if !Task.isCancelled, let fallback = try? await generator.image(at: .zero).image {
                return UIImage(cgImage: fallback)
            }
            return nil
        }

        if let generated {
            box.cache.setObject(generated, forKey: key)
        }
        return generated
    }
}

private struct UncheckedAVPlayerBox: @unchecked Sendable {
    let player: AVPlayer
}

private struct ReductionLottieBeatJumpRequest: Equatable {
    let beat: ConceptStoryBeat
    let nonce: Int
}

// MARK: - Sleek Fixed-Height Trigger Card + Native iPadOS Sheet (`ReductionConceptMediaDrawer`)

/// Fixed-height, zero-expansion trigger row inside `ReductionLabView`.
/// Presenting `原理动态演示` in a native iPadOS `.sheet` eliminates parent `ScrollView` height
/// expansion, hit-test desync, and inline `VideoPlayer` gesture conflicts while guaranteeing a
/// permanently pinned 44×44pt close button and strictly single-active-card mounting.
internal struct ReductionConceptMediaDrawer: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let scenarioId: String
    let animations: [AnimationManifestItem]
    let containerWidth: CGFloat

    @State private var isMediaSheetPresented: Bool = false

    private var validAnimations: [AnimationManifestItem] {
        animations.filter { !$0.isMastheadOrChromeAsset }
    }

    private var mediaCountSummary: String {
        let lottieCount = validAnimations.filter(\.isLottie).count
        let videoCount = validAnimations.filter(\.isVideo).count
        switch (lottieCount, videoCount) {
        case (let l, let v) where l > 0 && v > 0:
            return "\(l) 图解 · \(v) 短片"
        case (let l, 0) where l > 0:
            return "\(l) 图解"
        case (0, let v) where v > 0:
            return "\(v) 短片"
        default:
            return "\(validAnimations.count) 项演示"
        }
    }

    private func setSheetPresented(_ target: Bool) {
        guard isMediaSheetPresented != target else { return }
        isMediaSheetPresented = target
    }

    private func openMediaSheet() {
        guard !validAnimations.isEmpty else { return }
        StudioHaptics.selection()
        setSheetPresented(true)
    }

    private func closeMediaSheet() {
        setSheetPresented(false)
    }

    var body: some View {
        if validAnimations.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HairlineDivider()

                Button(action: openMediaSheet) {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: "play.circle.fill")
                            .font(EditorialFonts.scaled(20, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2.5) {
                            Text("原理动态演示")
                                .font(EditorialFonts.scaled(
                                    15,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                ))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Text(mediaCountSummary)
                                .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 10)

                        HStack(spacing: 5) {
                            Text("打开演示")
                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.accentTint, in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .fill(palette.folio)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .strokeBorder(
                                palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.25 : 0.6
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.988, pressedOpacity: 0.90))
                .accessibilityIdentifier("reduction_concept_media_trigger")
                .accessibilityLabel("打开原理动态演示，包含 \(mediaCountSummary)")
                .accessibilityHint("以独立视图打开交互动态图解与概念短片")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(isPresented: $isMediaSheetPresented) {
                ReductionConceptMediaSheetView(
                    animations: validAnimations,
                    mediaCountSummary: mediaCountSummary,
                    initialContainerWidth: containerWidth,
                    onClose: { closeMediaSheet() }
                )
                .environment(store)
                .environment(repository)
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .environment(\.owningWorkspaceMode, .reduction)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .background {
                if isMediaSheetPresented {
                    ZStack {
                        ReductionSubmodeLeaveEquationalGuard {
                            closeMediaSheet()
                        }
                        WorkspaceActiveModeGuard(owningMode: .reduction) {
                            closeMediaSheet()
                        }
                    }
                }
            }
            .onChange(of: scenarioId) { _, _ in
                closeMediaSheet()
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.debugSetPrincipleExpanded"))) { note in
                if let targetId = note.userInfo?["scenarioId"] as? String, targetId != scenarioId {
                    return
                }
                guard let target = note.userInfo?["expanded"] as? Bool else { return }
                setSheetPresented(target)
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkToggleReductionPrinciple"))) { note in
                if let explicit = note.userInfo?["expanded"] as? Bool {
                    setSheetPresented(explicit)
                } else {
                    setSheetPresented(!isMediaSheetPresented)
                }
            }
            #endif
        }
    }
}

// MARK: - Bulletproof Native Sheet With Pinned Top Close Bar & Single-Active-Card Switcher

private struct ReductionConceptMediaSheetView: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    let animations: [AnimationManifestItem]
    let mediaCountSummary: String
    let initialContainerWidth: CGFloat
    let onClose: () -> Void

    @State private var selectedIndex: Int = 0
    @State private var sheetWidth: CGFloat

    init(
        animations: [AnimationManifestItem],
        mediaCountSummary: String,
        initialContainerWidth: CGFloat,
        onClose: @escaping () -> Void
    ) {
        self.animations = animations
        self.mediaCountSummary = mediaCountSummary
        self.initialContainerWidth = initialContainerWidth
        self.onClose = onClose
        let seeded = (initialContainerWidth.isFinite && initialContainerWidth > 240) ? min(initialContainerWidth, 740) : 680
        self._sheetWidth = State(initialValue: seeded)
    }

    private var safeSelectedIndex: Int {
        guard !animations.isEmpty else { return 0 }
        return min(max(selectedIndex, 0), animations.count - 1)
    }

    private var activeItem: AnimationManifestItem? {
        guard !animations.isEmpty else { return nil }
        return animations[safeSelectedIndex]
    }

    private var pillTitles: [String] {
        let totalLottie = animations.filter(\.isLottie).count
        let totalVideo = animations.filter(\.isVideo).count
        var lottieSeen = 0
        var videoSeen = 0
        return animations.map { item in
            if item.isLottie {
                lottieSeen += 1
                return totalLottie > 1 ? "图解 \(lottieSeen)" : "图解"
            } else {
                videoSeen += 1
                return totalVideo > 1 ? "短片 \(videoSeen)" : "短片"
            }
        }
    }

    private func closeSheetImmediately() {
        StudioHaptics.selection()
        onClose()
        dismiss()
    }

    private func selectItem(at index: Int) {
        guard animations.indices.contains(index), index != safeSelectedIndex else { return }
        StudioHaptics.selection()
        // Non-animated swap guarantees the previous VideoPlayer/Lottie unmounts cleanly
        // without holding two concurrent render layers during a crossfade.
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            selectedIndex = index
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            pinnedHeaderBar
                .zIndex(20)

            HairlineDivider()

            if animations.count > 1 {
                mediaSwitcherBar
                    .zIndex(15)

                HairlineDivider()
            }

            ScrollView {
                if let item = activeItem {
                    ReductionConceptMediaCard(
                        item: item,
                        mediaURL: item.isVideo ? repository.mediaURL(forResource: item.resourceName) : nil,
                        containerWidth: max(sheetWidth - 32, 260)
                    )
                    .id(item.id)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 740, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .background(palette.canvas)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { proxy in
            let w = proxy.size.width
            guard w.isFinite, w > 0 else { return 0 }
            return floor(w)
        } action: { width in
            guard width > 0, abs(sheetWidth - width) >= 1 else { return }
            sheetWidth = width
        }
        .accessibilityElement(children: .contain)
    }

    private var pinnedHeaderBar: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "play.rectangle.on.rectangle.fill")
                    .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text("原理动态演示")
                        .font(EditorialFonts.scaled(
                            16.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    Text(mediaCountSummary)
                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            Button(action: closeSheetImmediately) {
                HStack(spacing: 5) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .accessibilityHidden(true)
                    Text("完成")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(palette.linen, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.1 : 0.6
                        )
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.86))
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("reduction_concept_media_close")
            .accessibilityLabel("关闭原理动态演示")
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(palette.canvas)
    }

    private var mediaSwitcherBar: some View {
        let labels = pillTitles
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(animations.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = idx == safeSelectedIndex
                    let title = labels.indices.contains(idx) ? labels[idx] : "演示 \(idx + 1)"

                    Button {
                        selectItem(at: idx)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.isLottie ? "waveform.path.ecg" : "film")
                                .font(.system(size: 11.5, weight: .semibold))
                                .accessibilityHidden(true)

                            Text(title)
                                .font(EditorialFonts.scaled(
                                    13,
                                    weight: isSelected ? .semibold : .medium,
                                    scale: fontScale
                                ))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.accent : palette.folio)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.1 : 0.6
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                    .accessibilityIdentifier("reduction_concept_media_tab_\(idx)")
                    .accessibilityLabel("切换至 \(title)：\(item.title)")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(palette.canvas)
    }
}

// MARK: - Single Active Concept Media Card (Zero 10Hz Parent State Churn, Zero-Stall Video Teardown)

private struct ReductionConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.legibilityWeight) private var legibilityWeight

    let item: AnimationManifestItem
    let mediaURL: URL?
    let containerWidth: CGFloat

    // Strictly coarse-grained card state: NEVER mutated by 10Hz Lottie progress ticks!
    @State private var isMediaPlaying: Bool = false
    @State private var activeLottieBeatIndex: Int
    @State private var lottieJumpRequest: ReductionLottieBeatJumpRequest?

    // Video state
    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    init(item: AnimationManifestItem, mediaURL: URL?, containerWidth: CGFloat) {
        self.item = item
        self.mediaURL = mediaURL
        self.containerWidth = containerWidth

        let initialIdx: Int
        if item.isLottie, let beats = item.storyBeats, !beats.isEmpty {
            let loop: LottieLoopMode = item.resourceName.contains("seal") ? .playOnce : .loop
            let initialProgress = LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: loop
            )
            initialIdx = Self.resolveLottieBeatIndex(progress: initialProgress, beats: beats)
        } else {
            initialIdx = 0
        }
        _activeLottieBeatIndex = State(initialValue: initialIdx)
    }

    private static func resolveLottieBeatIndex(progress: Double, beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(progress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    private var resolvedVideoURL: URL? {
        if let mediaURL { return mediaURL }
        guard item.isVideo else { return nil }
        return CurriculumRepository.resolveMediaURL(forResource: item.resourceName)
    }

    private var lottieLoopMode: LottieLoopMode {
        item.resourceName.contains("seal") ? .playOnce : .loop
    }

    private var resolvedDarkTheme: Bool {
        palette.isAdaptive ? (colorScheme == .dark) : palette.isDark
    }

    private var stageWidth: CGFloat {
        let safeContainer = (containerWidth.isFinite && containerWidth > 0) ? containerWidth : 680
        return floor(min(max(safeContainer - 40, 220), 676))
    }

    private var videoStageHeight: CGFloat {
        max(124, floor(stageWidth * 9.0 / 16.0))
    }

    private var railAccent: Color {
        isMediaPlaying ? palette.accent : palette.subtleCodeRail
    }

    var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            cardContent
                .padding(18)
                .padding(.leading, 2.5)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(railAccent)
                        .frame(width: 2.5)
                        .accessibilityHidden(true)
                }
                .background(palette.folio)
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                )
                .task(id: item.id) {
                    await prepareVideoPosterIfNeeded()
                }
                .background {
                    if activePlayer != nil {
                        ZStack {
                            WorkspaceActiveModeGuard(owningMode: .reduction) {
                                teardownVideoPlayer()
                            }
                            ReductionSubmodeLeaveEquationalGuard {
                                teardownVideoPlayer()
                            }
                        }
                    }
                }
                .onDisappear {
                    teardownVideoPlayer()
                    isMediaPlaying = false
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        teardownVideoPlayer()
                        isMediaPlaying = false
                    }
                }
                .accessibilityElement(children: .contain)
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReductionConceptHeaderView(
                item: item,
                showStopVideoButton: item.isVideo && activePlayer != nil,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                onStopVideo: { teardownVideoPlayer() }
            )

            mediaStageSection

            if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                ReductionConceptTakeawayView(
                    takeaway: takeaway,
                    isVideo: item.isVideo,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight
                )
            }

            storyAndDescriptionSection

            if !item.concepts.isEmpty {
                ReductionConceptTagsStripView(
                    concepts: item.concepts,
                    palette: palette,
                    fontScale: fontScale
                )
            }
        }
    }

    @ViewBuilder
    private var mediaStageSection: some View {
        if item.isVideo {
            ReductionManimVideoStageView(
                item: item,
                stageWidth: stageWidth,
                stageHeight: videoStageHeight,
                activePlayer: activePlayer,
                videoPoster: videoPoster,
                canPlay: resolvedVideoURL != nil,
                palette: palette,
                fontScale: fontScale,
                onStartPlayback: { startVideoPlayback() }
            )
        } else {
            ReductionLottieInteractivePlayer(
                item: item,
                loopMode: lottieLoopMode,
                isDarkTheme: resolvedDarkTheme,
                reduceMotion: reduceMotion,
                stageWidth: stageWidth,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                jumpRequest: lottieJumpRequest,
                onPlayingStateChange: { playing in
                    if isMediaPlaying != playing {
                        isMediaPlaying = playing
                    }
                },
                onActiveBeatIndexChange: { beatIdx in
                    if activeLottieBeatIndex != beatIdx {
                        activeLottieBeatIndex = beatIdx
                    }
                }
            )
        }
    }

    @ViewBuilder
    private var storyAndDescriptionSection: some View {
        if let beats = item.storyBeats, !beats.isEmpty {
            ReductionConceptStoryBeatsView(
                beats: beats,
                isVideo: item.isVideo,
                isLottiePlaying: !item.isVideo && isMediaPlaying,
                hasActiveVideoPlayer: activePlayer != nil,
                activeVideoBeatId: activeStoryBeatId,
                activeLottieIndex: activeLottieBeatIndex,
                canPlayVideo: resolvedVideoURL != nil,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                onSelectBeat: { beat in
                    if item.isVideo {
                        seekAndPlayVideo(to: beat.startSeconds)
                    } else {
                        let nextNonce = (lottieJumpRequest?.nonce ?? 0) &+ 1
                        lottieJumpRequest = ReductionLottieBeatJumpRequest(beat: beat, nonce: nextNonce)
                    }
                }
            )
        } else if !item.description.isEmpty {
            EditorialInlineText(
                item.description,
                font: EditorialFonts.scaledFootnote(fontScale),
                color: palette.secondaryInk,
                codePointSize: 12.5,
                lineSpacing: 4,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func prepareVideoPosterIfNeeded() async {
        guard item.isVideo, videoPoster == nil, let url = resolvedVideoURL else { return }
        if let cached = ReductionVideoPosterCache.cachedPoster(for: url) {
            videoPoster = cached
            return
        }
        let generated = await ReductionVideoPosterCache.generatePoster(for: url)
        guard !Task.isCancelled else { return }
        videoPoster = generated
    }

    private func resolvedStoryBeatId(for seconds: Double) -> String? {
        guard let beats = item.storyBeats, !beats.isEmpty else { return nil }
        guard seconds.isFinite else { return beats.first?.id }
        var matched = beats[0]
        for beat in beats where seconds + 0.15 >= beat.startSeconds {
            matched = beat
        }
        return matched.id
    }

    private func seekAndPlayVideo(to startSeconds: Double) {
        guard item.isVideo, resolvedVideoURL != nil else { return }
        StudioHaptics.selection()
        let clamped = max(0.0, startSeconds)
        if let player = activePlayer {
            activeStoryBeatId = resolvedStoryBeatId(for: clamped)
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            startVideoPlayback(initialSeekSeconds: clamped)
        }
    }

    private func startVideoPlayback(initialSeekSeconds: Double? = nil) {
        guard let url = resolvedVideoURL else { return }
        teardownVideoPlayer()

        videoSessionToken &+= 1
        let sessionToken = videoSessionToken

        let playerItem = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        activePlayer = player
        isMediaPlaying = true

        let initialSeconds = max(0.0, initialSeekSeconds ?? 0.0)
        activeStoryBeatId = resolvedStoryBeatId(for: initialSeconds)

        if let beats = item.storyBeats, !beats.isEmpty {
            let beatsSnapshot = beats
            videoTimeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                queue: .main
            ) { time in
                let sec = time.seconds
                guard sec.isFinite else { return }
                var matched = beatsSnapshot[0]
                for beat in beatsSnapshot where sec + 0.15 >= beat.startSeconds {
                    matched = beat
                }
                let matchedId = matched.id
                Task { @MainActor in
                    guard videoSessionToken == sessionToken, activePlayer != nil else { return }
                    if activeStoryBeatId != matchedId {
                        activeStoryBeatId = matchedId
                    }
                }
            }
        }

        if initialSeconds > 0.05 {
            let target = CMTime(seconds: initialSeconds, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()

        videoEndTask = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: playerItem
            ) {
                guard !Task.isCancelled, videoSessionToken == sessionToken else { return }
                teardownVideoPlayer()
                break
            }
        }
    }

    /// Instant (<2ms) UI detach + non-blocking CoreMedia item teardown.
    /// Detaches `activePlayer = nil` and pauses synchronously so audio/video stop immediately,
    /// then releases the underlying `AVPlayerItem` off-main-thread after `VideoPlayer` unmounts
    /// so closing the sheet or switching cards NEVER stalls on CoreMedia IPC.
    private func teardownVideoPlayer() {
        videoSessionToken &+= 1
        videoEndTask?.cancel()
        videoEndTask = nil
        activeStoryBeatId = nil

        guard let player = activePlayer else {
            videoTimeObserver = nil
            if item.isVideo && isMediaPlaying {
                isMediaPlaying = false
            }
            return
        }

        let observer = videoTimeObserver
        videoTimeObserver = nil
        activePlayer = nil
        isMediaPlaying = false

        if let observer {
            player.removeTimeObserver(observer)
        }
        player.pause()
        player.isMuted = true

        let playerBox = UncheckedAVPlayerBox(player: player)
        Task { @MainActor in
            // Wait briefly for SwiftUI/UIKit to dismantle `AVPlayerViewController` KVO observers
            try? await Task.sleep(nanoseconds: 120_000_000)
            await Task.detached(priority: .utility) {
                playerBox.player.replaceCurrentItem(with: nil)
            }.value
        }
    }
}

// MARK: - Isolated Lottie Interactive Player Leaf (Zero Parent 10Hz Re-Evaluation)

/// Owns `lottieProgress`, `TimelineView` playback state, scrubber, and beat-transition caption
/// inside a dedicated leaf subtree so continuous playback ticks NEVER re-evaluate the parent
/// card's header, takeaway, story beats list, or tags.
private struct ReductionLottieInteractivePlayer: View {
    @Environment(\.scenePhase) private var scenePhase

    let item: AnimationManifestItem
    let loopMode: LottieLoopMode
    let isDarkTheme: Bool
    let reduceMotion: Bool
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let jumpRequest: ReductionLottieBeatJumpRequest?
    let onPlayingStateChange: (Bool) -> Void
    let onActiveBeatIndexChange: (Int) -> Void

    @State private var isPlaying: Bool = false
    @State private var progress: Double
    @State private var speedIndex: Int = 1
    @State private var wasPlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var jumpTask: Task<Void, Never>?
    @State private var displayedBeatIndex: Int

    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    init(
        item: AnimationManifestItem,
        loopMode: LottieLoopMode,
        isDarkTheme: Bool,
        reduceMotion: Bool,
        stageWidth: CGFloat,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        legibilityWeight: LegibilityWeight?,
        jumpRequest: ReductionLottieBeatJumpRequest?,
        onPlayingStateChange: @escaping (Bool) -> Void,
        onActiveBeatIndexChange: @escaping (Int) -> Void
    ) {
        self.item = item
        self.loopMode = loopMode
        self.isDarkTheme = isDarkTheme
        self.reduceMotion = reduceMotion
        self.stageWidth = stageWidth
        self.palette = palette
        self.fontScale = fontScale
        self.legibilityWeight = legibilityWeight
        self.jumpRequest = jumpRequest
        self.onPlayingStateChange = onPlayingStateChange
        self.onActiveBeatIndexChange = onActiveBeatIndexChange

        let initialProgress = LottieAnimationView.representativeStaticProgress(
            for: item.resourceName,
            loopMode: loopMode
        )
        _progress = State(initialValue: initialProgress)
        _lottieMeta = State(initialValue: LottieCache.shared.cachedAnimation(named: item.resourceName))
        let initialBeat = Self.beatIndex(for: initialProgress, in: item.storyBeats ?? [])
        _displayedBeatIndex = State(initialValue: initialBeat)
    }

    private static func beatIndex(for progress: Double, in beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(progress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    private var speed: Double {
        Self.speedOptions[speedIndex % Self.speedOptions.count]
    }

    private var stageHeight: CGFloat {
        let ratio: CGFloat = {
            guard let meta = lottieMeta, meta.width > 0, meta.height > 0 else { return 16.0 / 9.0 }
            let r = CGFloat(meta.width / meta.height)
            return (r.isFinite && r > 0.25 && r < 4.0) ? r : (16.0 / 9.0)
        }()
        return max(124, floor(stageWidth / ratio))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReductionLottieCanvasStageView(
                item: item,
                loopMode: loopMode,
                speed: speed,
                isPlaying: isPlaying,
                isDarkTheme: isDarkTheme,
                reduceMotion: reduceMotion,
                stageWidth: stageWidth,
                stageHeight: stageHeight,
                palette: palette,
                fontScale: fontScale,
                progress: $progress,
                onTogglePlayback: { togglePlayback() }
            )

            if let beats = item.storyBeats, !beats.isEmpty {
                ReductionLottieCaptionStripView(
                    beats: beats,
                    activeIndex: displayedBeatIndex,
                    stageWidth: stageWidth,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight
                )
                .equatable()
            }

            ReductionLottieControlsBarView(
                isPlaying: isPlaying,
                reduceMotion: reduceMotion,
                speedIndex: speedIndex,
                speedOptions: Self.speedOptions,
                stageWidth: stageWidth,
                palette: palette,
                fontScale: fontScale,
                progress: $progress,
                onTogglePlayback: { togglePlayback() },
                onStepFrame: { stepFrame(delta: $0) },
                onScrubEditingChanged: { handleScrubEditing($0) },
                onSelectSpeedIndex: { selectSpeed($0) }
            )
        }
        .task(id: item.resourceName) {
            await loadMetaIfNeeded()
        }
        .background {
            if isPlaying {
                ZStack {
                    WorkspaceActiveModeGuard(owningMode: .reduction) {
                        stopPlaybackImmediately()
                    }
                    ReductionSubmodeLeaveEquationalGuard {
                        stopPlaybackImmediately()
                    }
                }
            }
        }
        .onChange(of: progress) { _, newProgress in
            syncBeatTransitionIfNeeded(for: newProgress)
        }
        .onChange(of: isPlaying) { _, playing in
            onPlayingStateChange(playing)
        }
        .onChange(of: jumpRequest) { _, request in
            guard let request else { return }
            jump(to: request.beat)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                stopPlaybackImmediately()
            }
        }
        .onDisappear {
            stopPlaybackImmediately()
        }
    }

    private func loadMetaIfNeeded() async {
        guard lottieMeta == nil else { return }
        if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
            lottieMeta = cached
        } else {
            let loaded = await LottieCache.shared.animationAsync(named: item.resourceName)
            guard !Task.isCancelled else { return }
            lottieMeta = loaded
        }
    }

    /// Throttles caption and parent beat-highlight updates strictly to beat-index transitions
    /// (~3× per animation cycle) rather than 10Hz continuous progress ticks.
    private func syncBeatTransitionIfNeeded(for newProgress: Double) {
        guard let beats = item.storyBeats, !beats.isEmpty else { return }
        let nextIndex = Self.beatIndex(for: newProgress, in: beats)
        guard nextIndex != displayedBeatIndex else { return }
        displayedBeatIndex = nextIndex
        onActiveBeatIndexChange(nextIndex)
    }

    private func stopPlaybackImmediately() {
        jumpTask?.cancel()
        jumpTask = nil
        if isPlaying {
            isPlaying = false
        }
    }

    private func togglePlayback() {
        guard !reduceMotion else { return }
        jumpTask?.cancel()
        jumpTask = nil
        StudioHaptics.tap()
        if !isPlaying && loopMode == .playOnce && progress >= 0.995 {
            progress = 0.0
        }
        isPlaying.toggle()
    }

    private func handleScrubEditing(_ editing: Bool) {
        if editing {
            jumpTask?.cancel()
            jumpTask = nil
            wasPlayingBeforeScrub = isPlaying
            isPlaying = false
        } else if wasPlayingBeforeScrub && !reduceMotion {
            isPlaying = true
        }
    }

    private func selectSpeed(_ index: Int) {
        let clamped = index % Self.speedOptions.count
        guard speedIndex != clamped else { return }
        StudioHaptics.selection()
        speedIndex = clamped
    }

    private func stepFrame(delta: Double) {
        jumpTask?.cancel()
        jumpTask = nil
        isPlaying = false
        let total = max(1.0, lottieMeta?.totalFrames ?? 240.0)
        let next = progress + (delta / total)
        if loopMode == .playOnce {
            progress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            progress = wrapped
        }
    }

    private func jump(to beat: ConceptStoryBeat) {
        StudioHaptics.selection()
        jumpTask?.cancel()
        jumpTask = nil

        let wasPlaying = isPlaying && !reduceMotion
        if wasPlaying {
            let playStart = min(max(beat.startSeconds, 0.0), 0.96)
            isPlaying = false
            jumpTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                progress = playStart
                await Task.yield()
                guard !Task.isCancelled else { return }
                isPlaying = true
                jumpTask = nil
            }
        } else {
            let showcaseOffset = 0.14
            progress = min(max(beat.startSeconds + showcaseOffset, 0.0), 0.96)
        }
    }
}

// MARK: - Shallow Opaque Subviews for `ReductionConceptMediaCard`

private struct ReductionConceptHeaderView: View {
    let item: AnimationManifestItem
    let showStopVideoButton: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onStopVideo: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    EditorialBadge(
                        item.isVideo ? "概念精讲短片" : "交互动态图解",
                        tone: .neutral,
                        systemImage: item.isVideo ? "film" : "waveform.path.ecg"
                    )

                    if !item.durationLabel.isEmpty {
                        Text(item.durationLabel)
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !item.subtitle.isEmpty {
                    EditorialInlineText(
                        item.subtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if showStopVideoButton {
                Button(action: onStopVideo) {
                    Label("停止播放", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .accessibilityLabel("停止并释放视频播放器")
            }
        }
    }
}

private struct ReductionManimVideoStageView: View {
    let item: AnimationManifestItem
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let activePlayer: AVPlayer?
    let videoPoster: UIImage?
    let canPlay: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onStartPlayback: () -> Void

    var body: some View {
        ZStack {
            if let player = activePlayer {
                VideoPlayer(player: player)
                    .frame(width: stageWidth, height: stageHeight)
            } else {
                Button(action: onStartPlayback) {
                    ZStack {
                        EditorialPalette.dark.canvas

                        if let poster = videoPoster {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFill()
                                .frame(width: stageWidth, height: stageHeight)
                                .clipped()
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "film")
                                    .font(.title2)
                                    .foregroundStyle(Color.white.opacity(0.45))
                                Text(item.subtitle)
                                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                                    .foregroundStyle(Color.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            .padding(20)
                        }

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.42)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)

                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 48, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .accessibilityHidden(true)

                        if !item.durationLabel.isEmpty {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Text(item.durationLabel)
                                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.58), in: Capsule())
                                }
                                .padding(10)
                            }
                        }
                    }
                    .frame(width: stageWidth, height: stageHeight)
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
                .disabled(!canPlay)
                .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
            }
        }
        .frame(width: stageWidth, height: stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieCanvasStageView: View {
    let item: AnimationManifestItem
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let isDarkTheme: Bool
    let reduceMotion: Bool
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Button(action: onTogglePlayback) {
                LottieAnimationView(
                    name: item.resourceName,
                    loopMode: loopMode,
                    speed: speed,
                    isPlaying: isPlaying,
                    isDarkTheme: isDarkTheme,
                    progress: $progress
                )
                .frame(width: stageWidth, height: stageHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(item.title) 交互动效图解")
            .accessibilityValue(item.subtitle)
            .accessibilityHint(isPlaying ? "轻点暂停动效" : "轻点播放动效")
        }
        .frame(width: stageWidth, height: stageHeight)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// Strictly beat-transition-driven caption strip (`Equatable`, NO raw `progress` dependency),
/// so continuous Lottie playback NEVER re-evaluates its `EditorialInlineText` layout except on beat boundaries.
private struct ReductionLottieCaptionStripView: View, Equatable {
    let beats: [ConceptStoryBeat]
    let activeIndex: Int
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.activeIndex == rhs.activeIndex
            && lhs.beats.count == rhs.beats.count
            && lhs.stageWidth == rhs.stageWidth
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let clampedIndex = min(max(activeIndex, 0), beats.count - 1)
        let activeBeat = beats[clampedIndex]

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                Text(activeBeat.timeRange)
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.folio.opacity(0.84), in: Capsule())

                Spacer(minLength: 6)

                Text("阶段 \(clampedIndex + 1) / \(beats.count)")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(width: stageWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieControlsBarView: View {
    let isPlaying: Bool
    let reduceMotion: Bool
    let speedIndex: Int
    let speedOptions: [Double]
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void
    let onStepFrame: (Double) -> Void
    let onScrubEditingChanged: (Bool) -> Void
    let onSelectSpeedIndex: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTogglePlayback) {
                Image(systemName: isPlaying && !reduceMotion ? "pause.fill" : "play.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentForeground)
                    .frame(width: 34, height: 34)
                    .background(palette.accent, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
            .disabled(reduceMotion)
            .accessibilityLabel(isPlaying ? "暂停动态图解" : "播放动态图解")

            Button {
                StudioHaptics.selection()
                onStepFrame(-12)
            } label: {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("后退步进")

            Button {
                StudioHaptics.selection()
                onStepFrame(12)
            } label: {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("前进步进")

            Slider(
                value: $progress,
                in: 0.0...1.0,
                onEditingChanged: onScrubEditingChanged
            )
            .tint(palette.accent)
            .frame(minWidth: 96, maxWidth: .infinity)
            .layoutPriority(1)
            .accessibilityLabel("动态图解时间轴")

            ReductionLottieSpeedControlView(
                speedIndex: speedIndex,
                speedOptions: speedOptions,
                showExpandedPills: stageWidth >= 480,
                palette: palette,
                fontScale: fontScale,
                onSelectSpeedIndex: onSelectSpeedIndex
            )
        }
        .frame(width: stageWidth, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieSpeedControlView: View {
    let speedIndex: Int
    let speedOptions: [Double]
    let showExpandedPills: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onSelectSpeedIndex: (Int) -> Void

    private func label(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
    }

    var body: some View {
        let safeIdx = speedOptions.isEmpty ? 0 : (speedIndex % speedOptions.count)
        if showExpandedPills {
            HStack(spacing: 2) {
                ForEach(Array(speedOptions.enumerated()), id: \.element) { idx, option in
                    let isSelected = safeIdx == idx
                    Button {
                        onSelectSpeedIndex(idx)
                    } label: {
                        Text(label(for: option))
                            .font(EditorialFonts.scaledCode(11, weight: isSelected ? .semibold : .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(isSelected ? palette.folio : Color.clear))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                }
            }
            .padding(3)
            .background(palette.linen, in: Capsule(style: .continuous))
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .fixedSize(horizontal: true, vertical: false)
        } else {
            let currentLabel = speedOptions.isEmpty ? "1.0×" : label(for: speedOptions[safeIdx])
            Button {
                onSelectSpeedIndex(safeIdx + 1)
            } label: {
                Text(currentLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.linen, in: Capsule(style: .continuous))
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

private struct ReductionConceptTakeawayView: View {
    let takeaway: String
    let isVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        EditorialInlineText(
            takeaway,
            font: EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale),
            color: palette.ink,
            codePointSize: 13,
            lineSpacing: 3.5,
            alignment: .leading,
            showCodeBackground: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }
}

private struct ReductionConceptStoryBeatsView: View {
    let beats: [ConceptStoryBeat]
    let isVideo: Bool
    let isLottiePlaying: Bool
    let hasActiveVideoPlayer: Bool
    let activeVideoBeatId: String?
    let activeLottieIndex: Int
    let canPlayVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectBeat: (ConceptStoryBeat) -> Void

    var body: some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeVideoBeatId }

        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isVideo ? "分幕讲解" : "分阶段讲解")
                    .font(
                        EditorialFonts.scaled(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 8)

                if isVideo {
                    if let activeVideoIndex, hasActiveVideoPlayer {
                        Text("\(activeVideoIndex + 1) / \(beats.count)")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .lineLimit(1)
                    }
                } else if isLottiePlaying {
                    Text("\(activeLottieIndex + 1) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    if idx > 0 {
                        HairlineDivider()
                    }
                    ReductionConceptStoryBeatRowView(
                        beat: beat,
                        isVideo: isVideo,
                        isActive: isVideo ? (hasActiveVideoPlayer && activeVideoBeatId == beat.id) : (idx == activeLottieIndex),
                        isPlaying: isVideo ? hasActiveVideoPlayer : isLottiePlaying,
                        isDisabled: isVideo && !canPlayVideo,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight,
                        onSelect: { onSelectBeat(beat) }
                    )
                }
            }
        }
    }
}

private struct ReductionConceptStoryBeatRowView: View {
    let beat: ConceptStoryBeat
    let isVideo: Bool
    let isActive: Bool
    let isPlaying: Bool
    let isDisabled: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(beat.timeRange)
                        .font(EditorialFonts.scaledCode(11, weight: isActive ? .semibold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                    Spacer(minLength: 6)

                    Image(systemName: isActive ? (isVideo || isPlaying ? "waveform" : "scope") : (isVideo ? "play.circle" : "arrow.right.circle"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                        .accessibilityHidden(true)
                }

                EditorialInlineText(
                    beat.title,
                    font: EditorialFonts.scaled(
                        13.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ),
                    color: isActive ? palette.accent : palette.ink,
                    codePointSize: 13,
                    lineSpacing: 2.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)

                if let formula = beat.formula, !formula.isEmpty {
                    Text(formula)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                EditorialInlineText(
                    beat.explanation,
                    font: EditorialFonts.scaled(13, scale: fontScale),
                    color: isActive ? palette.ink : palette.secondaryInk,
                    codePointSize: 12.5,
                    lineSpacing: 3.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 13)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isActive ? palette.accentTint : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
        .disabled(isDisabled)
    }
}

private struct ReductionConceptTagsStripView: View {
    let concepts: [String]
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        HStack(spacing: 6) {
            ForEach(concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
