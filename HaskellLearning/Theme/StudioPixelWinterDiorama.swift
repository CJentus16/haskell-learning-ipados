import CoreGraphics
import SwiftUI

// MARK: - 32-Bit Translucent Frosted Ice Slab Winter Diorama Pixel Easter Egg (Native VSync)

private final class EasterEggFrozenClock: @unchecked Sendable {
    var lastElapsed: Double = 0
    var hasNotifiedIceCover: Bool = false
}

/// Translucent 3-layer frosted ice slab overlay + silky native-VSync 32-bit winter story diorama displayed
/// inside an idle `StudioSidebarSearchField`. Mounts its `TimelineView` strictly while visible
/// (0.0% idle CPU/GPU when hidden), performs the reference-matched 4-stage organic freeze-in
/// (`0.00–1.05s` top-right frost dendrite + perimeter rim sweep → `1.05–1.90s` calm frosted-rim hold →
/// `1.90–4.90s` jagged 4-edge ice-sheet creep closing into a horizontal center slit with luminous
/// crystallization crest & progressive crack/bubble reveal → `4.90–5.65s` calm empty-ice breath),
/// hands off seamlessly at `4.90s` to the pre-rasterized `.drawingGroup()` static slab (zero per-frame
/// blur, ~0.15ms steady state), pauses instantaneously on interrupt so the exact last frame stays frozen
/// during pure-GPU opacity dissolve, and cycles across 4 continuous 24-second diegetic short films
/// (`96.0s` full cycle: `22.2s` diegetic story + `1.8s` serene 100%-still empty-ice breath; order:
/// Ice Fishing → Bilateral Ice Hockey → Alpine Skiing → Living Snowman).
struct StudioPixelSearchEasterEgg: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isDark: Bool
    let isHighContrast: Bool
    let isRunning: Bool
    let debugScene: String?
    let debugOffset: Double?
    let debugFrostProgress: Double?
    let onIceCoverChange: (@MainActor @Sendable (Bool) -> Void)?

    @State private var startDate: Date = .now
    @State private var clockBox = EasterEggFrozenClock()

    init(
        isDark: Bool,
        isHighContrast: Bool,
        isRunning: Bool,
        debugScene: String?,
        debugOffset: Double?,
        debugFrostProgress: Double? = nil,
        onIceCoverChange: (@MainActor @Sendable (Bool) -> Void)? = nil
    ) {
        self.isDark = isDark
        self.isHighContrast = isHighContrast
        self.isRunning = isRunning
        self.debugScene = debugScene
        self.debugOffset = debugOffset
        self.debugFrostProgress = debugFrostProgress
        self.onIceCoverChange = onIceCoverChange
    }

    private var effectiveRunning: Bool {
        guard debugFrostProgress == nil else { return false }
        return isRunning && !(store?.isReaderActivelyScrolling ?? false)
    }

    private func resolvedElapsed(for date: Date, running: Bool) -> Double {
        if running {
            let elapsed = max(0, date.timeIntervalSince(startDate))
            clockBox.lastElapsed = elapsed
            return elapsed
        }
        return clockBox.lastElapsed
    }

    private var resolvedIsDark: Bool {
        store.map { $0.readerAppearance == .dark } ?? isDark
    }

    private func notifyIceCoverOnceIfNeeded(
        effectiveFrostElapsed: Double,
        isInstantSteadyState: Bool
    ) {
        guard debugFrostProgress == nil,
              !isInstantSteadyState,
              !clockBox.hasNotifiedIceCover,
              effectiveFrostElapsed >= PixelWinterDioramaRenderer.frostCreepStartTime else {
            return
        }
        clockBox.hasNotifiedIceCover = true
        if let callback = onIceCoverChange {
            Task { @MainActor in
                callback(true)
            }
        }
    }

    var body: some View {
        let running = effectiveRunning
        let activeIsDark = resolvedIsDark
        let isInstantSteadyState = (debugFrostProgress == nil)
            && (reduceMotion || debugScene != nil || debugOffset != nil)

        TimelineView(.animation(paused: !running)) { timeline in
            let frameElapsed = resolvedElapsed(for: timeline.date, running: running)
            let effectiveFrostElapsed: Double = {
                if let debugFrostProgress {
                    return min(max(debugFrostProgress, 0.0), 1.0)
                        * PixelWinterDioramaRenderer.frostInDuration
                }
                return isInstantSteadyState
                    ? PixelWinterDioramaRenderer.frostInDuration
                    : frameElapsed
            }()
            let frostDone: Bool = {
                notifyIceCoverOnceIfNeeded(
                    effectiveFrostElapsed: effectiveFrostElapsed,
                    isInstantSteadyState: isInstantSteadyState
                )
                return effectiveFrostElapsed >= PixelWinterDioramaRenderer.frostInDuration
            }()

            ZStack {
                // Static 3-layer frosted ice slab + marbled wisps + top-right frost dendrite +
                // 4 hairline cracks + 12 trapped air bubbles + crisp 1pt outer border, pre-rasterized
                // ONCE via `.drawingGroup()` (0 per-frame blur). Equatable skips body diffing on
                // every 120Hz tick; flips cleanly to opacity 1.0 on the exact frame frost seals.
                StudioFrostedIceBackdrop(
                    isDark: activeIsDark,
                    isHighContrast: isHighContrast,
                    cornerRadius: StudioRadius.sm
                )
                .equatable()
                .opacity(frostDone ? 1.0 : 0.0)

                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    if !frostDone {
                        PixelWinterDioramaRenderer.drawFrostEntrance(
                            in: &context,
                            size: size,
                            elapsed: effectiveFrostElapsed,
                            cornerRadius: StudioRadius.sm,
                            isDark: activeIsDark,
                            isHighContrast: isHighContrast
                        )
                    } else if debugFrostProgress == nil {
                        let dioramaElapsed = isInstantSteadyState
                            ? frameElapsed
                            : (frameElapsed - PixelWinterDioramaRenderer.dioramaStartDelay)
                        if dioramaElapsed >= 0 {
                            PixelWinterDioramaRenderer.draw(
                                in: &context,
                                size: size,
                                elapsed: dioramaElapsed,
                                isDark: activeIsDark,
                                isHighContrast: isHighContrast,
                                debugScene: debugScene,
                                debugOffset: debugOffset
                            )
                        }
                    }
                }
            }
        }
        .onChange(of: running) { wasRunning, nowRunning in
            // Start cleanly from 0.0 on freeze-in begin, or resume from the exact paused
            // millisecond after Reader scrolling settles.
            if nowRunning && !wasRunning {
                startDate = Date().addingTimeInterval(-clockBox.lastElapsed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Static 3-layer frosted glacier ice slab with crisp 1pt outer rim, 1pt inset specular highlight ring,
/// ~5.5pt layered inner ice bevel gradient, subtle marbled glacier frost wisps, asymmetrical top-right
/// frost dendrite/fern, 4 edge-anchored hairline pixel cracks, and 12 trapped air bubbles —
/// pre-rasterized ONCE inside `.drawingGroup()` using the exact same `PixelWinterDioramaRenderer`
/// primitives as the freeze-in finale for 0-pop pixel-identical handoff and 0 per-frame blur.
private struct StudioFrostedIceBackdrop: View, Equatable {
    let isDark: Bool
    let isHighContrast: Bool
    let cornerRadius: CGFloat

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isDark == rhs.isDark
            && lhs.isHighContrast == rhs.isHighContrast
            && lhs.cornerRadius == rhs.cornerRadius
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            PixelWinterDioramaRenderer.drawCompleteStaticIceSlab(
                in: &context,
                size: size,
                cornerRadius: cornerRadius,
                isDark: isDark,
                isHighContrast: isHighContrast
            )
        }
        .clipShape(shape)
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// Pre-compiled high-resolution 32-bit pixel sprite sheets (`px = 0.65pt` miniature ambient scale,
/// selective hue-shifted outlines & 4-tone shading, `2×` pre-baked nearest-neighbor `CGImage`s with
/// `.interpolation(.low)` sub-pixel glide) and zero-allocation native-VSync winter story renderer.
/// Supports 4 rotating 100%-diegetic silent-film stories (`sceneDuration = 24.0s` each: `22.2s`
/// diegetic choreography + `1.8s` serene 100%-still empty-ice breath = `96.0s` full cycle):
///   0. `fishing` — 冰湖垂钓与收营 (Pull Sled → Pitch Tent + Amber Lantern → Auger Drill → Cast → 3-Beat Ballistic Catch → Collapse Tent & Drag Sled Out + 6-Stage Ice-Hole Freeze-Over)
///   1. `hockey`  — 冰球双侧三波入场与收场 (Bilateral 3-Wave Entrance: Centers + Goalies Pushing Nets + Wingers → Face-Off & Slap-Shot Goal → Bilateral Pack-Out & Trail Healing)
///   2. `skiing`  — 高山滑雪起跳与清雪 (Carve S-Turns → Carve Snow Kicker → Grab Spin & Tumble Recovery → Scatter Kicker into Powder Wave & Carve Out + Track Healing)
///   3. `snowman` — 冬日堆雪人与同行 (Roll & Stack 3 Tiers → Crimson Scarf Magic Awakening → Traveler & Living Snowman Hop Out Together + Trail Healing)
enum PixelWinterDioramaRenderer {
    /// Miniature ambient sprite pixel unit (`0.65pt` -> `14.3pt` characters, `-58%` area, serene headroom inside `38pt` inner search pill).
    private static let px: CGFloat = 0.65
    /// Static etched glass frost & hairline crack pixel unit (kept at `1.0pt` for static `.drawingGroup()` backdrop).
    private static let finePx: CGFloat = 1.0
    /// Harmonious animated trail, line & particle pixel unit scaled for `px = 0.65`.
    private static let animPx: CGFloat = 0.70
    /// Active story window inside each 24.0s slot (followed by 1.8s serene 100%-still empty-ice breath).
    private static let activeStoryDuration: Double = 22.2
    /// Total duration of each story slot (`22.2s` diegetic story + `1.8s` calm empty-ice breath = `24.0s`, `96.0s` full cycle).
    private static let sceneDuration: Double = 24.0

    // MARK: Reference-Matched 4-Stage Ice Freeze-In Choreography Timing
    /// End of Stage 1 (`0.00–1.05s`): top-right frost dendrite bloom + perimeter icy rim sweep.
    static let frostRimEndTime: Double = 1.05
    /// End of Stage 2 (`1.05–1.90s`): calm frosted-rim anticipation hold; Stage 3 inward creep begins here.
    static let frostCreepStartTime: Double = 1.90
    /// End of Stage 3 (`1.90–4.90s`): jagged 4-edge ice sheet seals center slit; switches seamlessly to static `.drawingGroup()` slab.
    static let frostInDuration: Double = 4.90
    /// End of Stage 4 (`4.90–5.65s`): `0.75s` serene settled empty-ice breath before the first pixel character enters.
    static let dioramaStartDelay: Double = 5.65

    private enum DioramaScene: Int, Sendable {
        case fishing = 0
        case hockey = 1
        case skiing = 2
        case snowman = 3

        static func parseDebug(_ raw: String?) -> DioramaScene? {
            guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !normalized.isEmpty else {
                return nil
            }
            switch normalized {
            case "fish", "fishing", "angler":
                return .fishing
            case "hockey", "skate", "skating":
                return .hockey
            case "ski", "skiing", "alpine":
                return .skiing
            case "snowman", "snow", "scarf":
                return .snowman
            default:
                return nil
            }
        }

        /// Climax start offset so QA `--debug-pixel-scene=<name>` captures iconic storytelling even without `--debug-pixel-offset`.
        var debugMidActionOffset: Double {
            switch self {
            case .fishing: return 9.4
            case .hockey: return 12.6
            case .skiing: return 9.0
            case .snowman: return 13.4
            }
        }
    }

    struct PixelSpan: Sendable {
        let x: Int
        let y: Int
        let length: Int
        let colorKey: UInt8
    }

    private static let sRGBColorSpace: CGColorSpace =
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    private static let rgbaBitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    )

    private final class SpriteImageCacheBox: @unchecked Sendable {
        let lock = NSLock()
        var lightImage: CGImage?
        var darkImage: CGImage?
        var lightReflection: CGImage?
        var darkReflection: CGImage?
    }

    struct PixelSprite: Sendable {
        let width: Int
        let height: Int
        let spans: [PixelSpan]
        private let cache = SpriteImageCacheBox()

        static func compile(_ rows: [String]) -> PixelSprite {
            let height = rows.count
            let width = rows.first?.count ?? 0
            var spans: [PixelSpan] = []
            spans.reserveCapacity(width * height / 3)

            for (y, row) in rows.enumerated() {
                let bytes = Array(row.utf8)
                var x = 0
                while x < bytes.count {
                    let key = bytes[x]
                    if key == UInt8(ascii: ".") {
                        x += 1
                        continue
                    }
                    var end = x + 1
                    while end < bytes.count && bytes[end] == key {
                        end += 1
                    }
                    spans.append(PixelSpan(x: x, y: y, length: end - x, colorKey: key))
                    x = end
                }
            }
            return PixelSprite(width: width, height: height, spans: spans)
        }

        /// Returns a lazily pre-baked, thread-safe nearest-neighbor `CGImage` for this sprite in the requested palette.
        func cachedImage(forPalette isDark: Bool) -> CGImage? {
            cache.lock.lock()
            if let hit = isDark ? cache.darkImage : cache.lightImage {
                cache.lock.unlock()
                return hit
            }
            cache.lock.unlock()

            guard let baked = bakeUprightImage(isDark: isDark) else { return nil }
            cache.lock.lock()
            if isDark {
                if let existing = cache.darkImage {
                    cache.lock.unlock()
                    return existing
                }
                cache.darkImage = baked
            } else {
                if let existing = cache.lightImage {
                    cache.lock.unlock()
                    return existing
                }
                cache.lightImage = baked
            }
            cache.lock.unlock()
            return baked
        }

        /// Returns a lazily pre-baked, vertically-flipped glossy ice reflection `CGImage` (bottom 9 rows with linear row falloff).
        func cachedReflectionImage(forPalette isDark: Bool) -> CGImage? {
            cache.lock.lock()
            if let hit = isDark ? cache.darkReflection : cache.lightReflection {
                cache.lock.unlock()
                return hit
            }
            cache.lock.unlock()

            guard let baked = bakeReflectionImage(isDark: isDark) else { return nil }
            cache.lock.lock()
            if isDark {
                if let existing = cache.darkReflection {
                    cache.lock.unlock()
                    return existing
                }
                cache.darkReflection = baked
            } else {
                if let existing = cache.lightReflection {
                    cache.lock.unlock()
                    return existing
                }
                cache.lightReflection = baked
            }
            cache.lock.unlock()
            return baked
        }

        private func bakeUprightImage(isDark: Bool) -> CGImage? {
            guard width > 0, height > 0 else { return nil }
            let bakeScale = 2
            let outW = width * bakeScale
            let outH = height * bakeScale
            let bytesPerRow = outW * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * outH)

            for span in spans {
                guard span.y >= 0, span.y < height,
                      let hex = PixelWinterDioramaRenderer.resolveColorHex(span.colorKey, isDark: isDark) else {
                    continue
                }
                let r = UInt8((hex >> 16) & 0xFF)
                let g = UInt8((hex >> 8) & 0xFF)
                let b = UInt8(hex & 0xFF)
                let startX = max(0, span.x)
                let endX = min(width, span.x + span.length)
                guard startX < endX else { continue }

                let outStartX = startX * bakeScale
                let outEndX = endX * bakeScale
                let row0Offset = (span.y * bakeScale) * bytesPerRow
                let row1Offset = row0Offset + bytesPerRow
                var idx0 = row0Offset + outStartX * 4
                var idx1 = row1Offset + outStartX * 4
                for _ in outStartX..<outEndX {
                    pixels[idx0] = r
                    pixels[idx0 + 1] = g
                    pixels[idx0 + 2] = b
                    pixels[idx0 + 3] = 255
                    pixels[idx1] = r
                    pixels[idx1 + 1] = g
                    pixels[idx1 + 2] = b
                    pixels[idx1 + 3] = 255
                    idx0 += 4
                    idx1 += 4
                }
            }
            return Self.makeCGImage(pixels: pixels, width: outW, height: outH, bytesPerRow: bytesPerRow)
        }

        private func bakeReflectionImage(isDark: Bool) -> CGImage? {
            let reflectionRows = min(9, height)
            guard width > 0, reflectionRows > 0 else { return nil }
            let bakeScale = 2
            let minSourceY = height - reflectionRows
            let outW = width * bakeScale
            let outH = reflectionRows * bakeScale
            let bytesPerRow = outW * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * outH)

            for span in spans where span.y >= minSourceY && span.y < height {
                guard let hex = PixelWinterDioramaRenderer.resolveColorHex(span.colorKey, isDark: isDark) else {
                    continue
                }
                let distFromBottom = height - 1 - span.y
                let rowFalloff = max(0.0, 1.0 - Double(distFromBottom) / Double(reflectionRows))
                let alphaByte = UInt8(min(max((rowFalloff * 255.0).rounded(), 0.0), 255.0))
                guard alphaByte > 0 else { continue }
                let af = Double(alphaByte) / 255.0
                let r = min(alphaByte, UInt8((Double((hex >> 16) & 0xFF) * af).rounded()))
                let g = min(alphaByte, UInt8((Double((hex >> 8) & 0xFF) * af).rounded()))
                let b = min(alphaByte, UInt8((Double(hex & 0xFF) * af).rounded()))
                let startX = max(0, span.x)
                let endX = min(width, span.x + span.length)
                guard startX < endX else { continue }

                let outStartX = startX * bakeScale
                let outEndX = endX * bakeScale
                let row0Offset = (distFromBottom * bakeScale) * bytesPerRow
                let row1Offset = row0Offset + bytesPerRow
                var idx0 = row0Offset + outStartX * 4
                var idx1 = row1Offset + outStartX * 4
                for _ in outStartX..<outEndX {
                    pixels[idx0] = r
                    pixels[idx0 + 1] = g
                    pixels[idx0 + 2] = b
                    pixels[idx0 + 3] = alphaByte
                    pixels[idx1] = r
                    pixels[idx1 + 1] = g
                    pixels[idx1 + 2] = b
                    pixels[idx1 + 3] = alphaByte
                    idx0 += 4
                    idx1 += 4
                }
            }
            return Self.makeCGImage(pixels: pixels, width: outW, height: outH, bytesPerRow: bytesPerRow)
        }

        private static func makeCGImage(pixels: [UInt8], width: Int, height: Int, bytesPerRow: Int) -> CGImage? {
            let data = Data(pixels) as CFData
            guard let provider = CGDataProvider(data: data) else { return nil }
            return CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bytesPerRow,
                space: PixelWinterDioramaRenderer.sRGBColorSpace,
                bitmapInfo: PixelWinterDioramaRenderer.rgbaBitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
            )
        }
    }

    /// Retained for source compatibility with `StudioPixelWinterSprites.swift`.
    struct SnowflakeSeed: Sendable {
        let xPhase: Double
        let yPhase: Double
        let speedY: Double
        let driftX: Double
        let isForeground: Bool
    }

    // MARK: 46-Tone Calm Editorial Hue-Shifted Winter Palette with Selective Outlines (Sel-Out)

    private static func resolveColorHex(_ key: UInt8, isDark: Bool) -> UInt32? {
        switch key {
        // Selective Hue-Shifted Outlines (soft slate in Light, deep slate-indigo in Dark; zero harsh black)
        case UInt8(ascii: "k"):
            return isDark ? 0x1D283E : 0x2A3A54
        case UInt8(ascii: "v"):
            return isDark ? 0x38202D : 0x4A2E3D
        case UInt8(ascii: "e"):
            return isDark ? 0x1A343B : 0x24444C
        case UInt8(ascii: "z"):
            return isDark ? 0x362820 : 0x49372D
        case UInt8(ascii: "K"):
            return isDark ? 0x202C42 : 0x2E3E58

        // 4-Tone Snow & Sunlit White Ramp
        case UInt8(ascii: "W"):
            return 0xFFFFFF
        case UInt8(ascii: "I"):
            return isDark ? 0xE8F2FB : 0xEFF6FC
        case UInt8(ascii: "w"):
            return isDark ? 0xB8D4EA : 0xA8C8E0
        case UInt8(ascii: "x"):
            return isDark ? 0x7FA4C4 : 0x769AB9

        // Warm Skin & Soft Rosy Winter Cheek Ramp
        case UInt8(ascii: "S"):
            return 0xFBE3CC
        case UInt8(ascii: "s"):
            return 0xD4A486
        case UInt8(ascii: "p"):
            return 0xE5A3A9

        // 4-Tone Dusty Slate-Indigo Ramp (~28% calmer saturation)
        case UInt8(ascii: "B"):
            return 0xA3AECB
        case UInt8(ascii: "b"):
            return 0x6E7CB8
        case UInt8(ascii: "n"):
            return 0x4A568C
        case UInt8(ascii: "N"):
            return 0x323C63

        // 4-Tone Soft Berry-Terracotta Crimson Ramp (~28% calmer saturation)
        case UInt8(ascii: "R"):
            return 0xDF898F
        case UInt8(ascii: "r"):
            return 0xBE5E68
        case UInt8(ascii: "m"):
            return 0x8A3E4A
        case UInt8(ascii: "d"):
            return isDark ? 0x453244 : 0x523C50

        // 3-Tone Calm Spruce-Teal Ramp (~30% calmer saturation)
        case UInt8(ascii: "T"):
            return isDark ? 0x85CFCB : 0x72BEB8
        case UInt8(ascii: "t"):
            return isDark ? 0x469B98 : 0x3B8A86
        case UInt8(ascii: "j"):
            return isDark ? 0x2B6B6E : 0x265B5F

        // 5-Tone Warm Honey-Ochre / Soft Carrot Ramp (~28% calmer saturation)
        case UInt8(ascii: "Y"):
            return 0xF6E8B1
        case UInt8(ascii: "G"):
            return 0xE0B865
        case UInt8(ascii: "g"):
            return 0xB88B44
        case UInt8(ascii: "o"):
            return 0xDA8552
        case UInt8(ascii: "O"):
            return 0xA95E36

        // Cozy Cream Fur & Warm Wood / Leather Ramp
        case UInt8(ascii: "F"):
            return 0xFBF3E8
        case UInt8(ascii: "f"):
            return 0xD5C3AC
        case UInt8(ascii: "U"):
            return 0xD7AE7B
        case UInt8(ascii: "u"):
            return 0xA8794E
        case UInt8(ascii: "y"):
            return 0x734E33

        // Soft Glacier Cyan / Silver-Cyan Trout / Lambda Crystal Ramp (~30% calmer)
        case UInt8(ascii: "C"):
            return isDark ? 0x9BDCE6 : 0x73BFD0
        case UInt8(ascii: "c"):
            return isDark ? 0x5BAAC0 : 0x4796AC
        case UInt8(ascii: "q"):
            return isDark ? 0x3A6E94 : 0x356488
        case UInt8(ascii: "Q"):
            return isDark ? 0x7BC8DE : 0x3D89AC

        // Gleaming Steel / Skate Blade / Top Hat Ramp
        case UInt8(ascii: "M"):
            return isDark ? 0xE2EEF7 : 0x8299B0
        case UInt8(ascii: "a"):
            return isDark ? 0x9BB2C7 : 0x5C728A
        case UInt8(ascii: "A"):
            return 0x5F7087
        case UInt8(ascii: "D"):
            return 0x3A465C

        // 3-Tone Muted Alpine Pine Ramp
        case UInt8(ascii: "P"):
            return isDark ? 0x62B088 : 0x4E9671
        case UInt8(ascii: "E"):
            return isDark ? 0x3E8364 : 0x377256
        case UInt8(ascii: "L"):
            return isDark ? 0x285B47 : 0x244E3D

        // Soft Rose-Pink Heart Emote Ramp
        case UInt8(ascii: "H"):
            return isDark ? 0xE69CB6 : 0xD97D9D
        case UInt8(ascii: "h"):
            return isDark ? 0xC25B7E : 0xAD4D6E

        default:
            return nil
        }
    }

    private static func resolveColor(_ key: UInt8, isDark: Bool) -> Color {
        resolveColorHex(key, isDark: isDark).map { Color(hex: $0) } ?? .clear
    }

    /// Frost-crystal palette resolver for `topRightFrostFernSprite` & corner dendrites,
    /// rendering crisp white specular edges alongside `#6BB5E8` crystalline ice-blue branches.
    private static func resolveFrostColor(_ key: UInt8, isDark: Bool, isHighContrast: Bool) -> Color {
        let hcBoost = isHighContrast ? 1.18 : 1.0
        switch key {
        case UInt8(ascii: "W"), UInt8(ascii: "F"):
            return (isDark ? Color(hex: 0xE6F6FF) : Color(hex: 0xFFFFFF))
                .opacity(min(1.0, (isDark ? 0.56 : 0.84) * hcBoost))
        case UInt8(ascii: "I"):
            return (isDark ? Color(hex: 0xC6EAFF) : Color(hex: 0xEAF7FF))
                .opacity(min(1.0, (isDark ? 0.46 : 0.72) * hcBoost))
        case UInt8(ascii: "w"), UInt8(ascii: "f"), UInt8(ascii: "C"):
            return (isDark ? Color(hex: 0x8ED0FA) : Color(hex: 0x6BB5E8))
                .opacity(min(1.0, (isDark ? 0.40 : 0.66) * hcBoost))
        case UInt8(ascii: "x"), UInt8(ascii: "c"), UInt8(ascii: "Q"), UInt8(ascii: "q"):
            return (isDark ? Color(hex: 0x5CA4D8) : Color(hex: 0x529BD0))
                .opacity(min(1.0, (isDark ? 0.34 : 0.54) * hcBoost))
        default:
            return resolveColor(key, isDark: isDark)
                .opacity(min(1.0, (isDark ? 0.42 : 0.64) * hcBoost))
        }
    }

    // MARK: Top-Level 60fps Frame Entry Point (Calm Glassy Ice — Zero Continuous Snowstorm!)

    static func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        isHighContrast: Bool,
        debugScene: String?,
        debugOffset: Double? = nil
    ) {
        guard size.width >= 96, size.height >= 26 else { return }

        // 4 rotating diegetic stories × 24.0s = 96.0s full cycle:
        //   0: fishing (0–24s) → 1: hockey (24–48s) → 2: skiing (48–72s) → 3: snowman (72–96s)
        // Each slot runs 22.2s of 100%-diegetic choreography followed by a 1.8s serene empty-ice
        // breath (0.00% pixels changing on the glassy frosted pane!).
        let activeScene: DioramaScene
        let localT: Double
        if let forced = DioramaScene.parseDebug(debugScene) {
            activeScene = forced
            let startOffset = debugOffset ?? forced.debugMidActionOffset
            localT = (elapsed + startOffset).truncatingRemainder(dividingBy: sceneDuration)
        } else {
            let fullCycle = sceneDuration * 4.0
            let cycleT = (elapsed + (debugOffset ?? 0)).truncatingRemainder(dividingBy: fullCycle)
            let index = min(max(Int(floor(cycleT / sceneDuration)), 0), 3)
            activeScene = DioramaScene(rawValue: index) ?? .fishing
            localT = cycleT - Double(index) * sceneDuration
        }

        // 1.8s serene 100%-still empty-ice breath between scenes (0 pixels drawn).
        guard localT < activeStoryDuration else { return }

        switch activeScene {
        case .fishing:
            drawFishingScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .hockey:
            drawHockeyScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .skiing:
            drawSkiingScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .snowman:
            drawSnowmanScene(in: &context, size: size, localT: localT, isDark: isDark)
        }
    }

    // MARK: Static Frosted Ice Slab & Reference-Matched 4-Stage Freeze-In Choreography

    /// Renders the complete settled 3-layer frosted ice slab (translucent glacier wash, subtle marbled
    /// frost wisps, 4 edge-anchored hairline cracks, 12 trapped air bubbles, top-right frost dendrite,
    /// ~5.5pt layered inner bevel, crisp 1pt specular inset, and crisp 1pt outer ice border).
    /// Pre-rasterized ONCE in `StudioFrostedIceBackdrop`'s `.drawingGroup()`, and matches
    /// `drawFrostEntrance` at `elapsed == frostInDuration` pixel-for-pixel for a 0-pop handoff.
    static func drawCompleteStaticIceSlab(
        in context: inout GraphicsContext,
        size: CGSize,
        cornerRadius: CGFloat,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        guard size.width >= 96, size.height >= 26 else { return }
        let pillPath = Path(
            roundedRect: CGRect(origin: .zero, size: size),
            cornerRadius: cornerRadius,
            style: .continuous
        )
        var clipped = context
        clipped.clip(to: pillPath)
        drawIceSlabInterior(
            in: &clipped,
            size: size,
            pillPath: pillPath,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawCracksAndBubbles(
            in: &clipped,
            size: size,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawTopRightFrostFern(
            in: &clipped,
            size: size,
            bloom: 1.0,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawPerimeterIceRim(
            in: &clipped,
            size: size,
            cornerRadius: cornerRadius,
            intensity: 1.0,
            shimmer: 0.0,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
    }

    /// Reference-matched 4-stage organic freeze-in choreography (`0.00s → 4.90s`) rendered at native 120Hz:
    ///   - Stage 1 (`0.00–1.05s`): Top-right frost dendrite blooms outward + icy perimeter rim sweeps around all 4 edges.
    ///   - Stage 2 (`1.05–1.90s`): Calm frosted-rim anticipation hold over the clear interior with subtle crystalline shimmer.
    ///   - Stage 3 (`1.90–4.90s`): Organic jagged ice sheet creeps inward from all 4 edges with a luminous 3-layer
    ///     crystallization crest, progressively revealing marbled glacier wisps, hairline cracks, and air bubbles as it
    ///     narrows into a horizontal center slit, pinches shut, and dissolves cleanly into the settled static slab.
    static func drawFrostEntrance(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        cornerRadius: CGFloat,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        guard size.width >= 96, size.height >= 26 else { return }
        let t = min(max(elapsed, 0.0), frostInDuration)
        guard t > 0.001 else { return }

        let w = size.width
        let h = size.height
        let pillPath = Path(
            roundedRect: CGRect(origin: .zero, size: size),
            cornerRadius: cornerRadius,
            style: .continuous
        )

        var clipped = context
        clipped.clip(to: pillPath)

        if t < frostRimEndTime {
            // Stage 1: Cold rim chill sweeps smoothly with a feathered radial frost wave from
            // top-right corner around all 4 edges while the top-right frost dendrite crystallizes outward.
            let fernBloom = clamp01(t / 0.74)
            let rimSweep = clamp01((t - 0.05) / 0.96)
            let globalRim = smoothstep(0.24, frostRimEndTime, t)
            let waveCoreAlpha = max(globalRim, smoothstep(0.0, 0.28, rimSweep))

            if waveCoreAlpha > 0.004 {
                let maxR = hypot(w, h) * 1.18
                let feather = max(24.0, h * 0.95)
                let waveR = CGFloat(easeOutCubic(rimSweep)) * (maxR + feather)
                let waveOrigin = CGPoint(x: w - 2.0, y: 2.0)

                clipped.drawLayer { rimLayer in
                    drawPerimeterIceRim(
                        in: &rimLayer,
                        size: size,
                        cornerRadius: cornerRadius,
                        intensity: 1.0,
                        shimmer: 0.0,
                        isDark: isDark,
                        isHighContrast: isHighContrast
                    )
                    rimLayer.blendMode = .destinationIn
                    let maskGradient = Gradient(stops: [
                        .init(color: Color.white.opacity(waveCoreAlpha), location: 0.0),
                        .init(color: Color.white.opacity(globalRim), location: 1.0),
                    ])
                    rimLayer.fill(
                        pillPath,
                        with: .radialGradient(
                            maskGradient,
                            center: waveOrigin,
                            startRadius: max(0.0, waveR - feather),
                            endRadius: max(1.0, waveR + feather * 0.35)
                        )
                    )
                }
            }

            drawTopRightFrostFern(
                in: &clipped,
                size: size,
                bloom: fernBloom,
                isDark: isDark,
                isHighContrast: isHighContrast
            )
            return
        }

        if t < frostCreepStartTime {
            // Stage 2: Calm anticipation hold on the frosted perimeter rim + top-right fern
            // while the interior remains completely clear and legible.
            let holdProgress = clamp01((t - frostRimEndTime) / (frostCreepStartTime - frostRimEndTime))
            let shimmer = sin(holdProgress * .pi * 2.0) * 0.045

            drawTopRightFrostFern(
                in: &clipped,
                size: size,
                bloom: 1.0,
                isDark: isDark,
                isHighContrast: isHighContrast
            )
            drawPerimeterIceRim(
                in: &clipped,
                size: size,
                cornerRadius: cornerRadius,
                intensity: 1.0,
                shimmer: shimmer,
                isDark: isDark,
                isHighContrast: isHighContrast
            )

            // Gentle C¹ crystallization nucleation pulse right along the inner rim lip in the final
            // 0.26s, peaking and vanishing smoothly into Stage 3's breakout with zero frame snap.
            if t > frostCreepStartTime - 0.26 {
                let nucU = clamp01((t - (frostCreepStartTime - 0.26)) / 0.26)
                let nucleation = sin(nucU * .pi)
                if nucleation > 0.005 {
                    let insetRect = CGRect(origin: .zero, size: size).insetBy(dx: 2.2, dy: 2.2)
                    let insetPath = Path(
                        roundedRect: insetRect,
                        cornerRadius: max(1.0, cornerRadius - 2.0),
                        style: .continuous
                    )
                    let nucColor = isDark
                        ? Color(hex: 0xBCEBFF).opacity(0.24 * nucleation)
                        : Color(hex: 0xFFFFFF).opacity(0.38 * nucleation)
                    clipped.stroke(insetPath, with: .color(nucColor), lineWidth: 1.1)
                }
            }
            return
        }

        // Stage 3 (`1.90–4.90s`): Organic jagged ice sheet freezes inward from all 4 edges toward a
        // shrinking horizontal center slit, progressively revealing marbled frost wisps, hairline
        // cracks, and trapped air bubbles behind a luminous 3-layer crystallization crest.
        let rawCreep = clamp01((t - frostCreepStartTime) / (frostInDuration - frostCreepStartTime))
        let pockets = computeUnfrozenPockets(size: size, rawCreep: rawCreep)

        // 1. Frozen ice territory = pill minus unfrozen center pocket(s) via even-odd fill rule.
        var frozenPath = pillPath
        for pocket in pockets {
            frozenPath.addPath(pocket.path)
        }
        var frozenCtx = clipped
        frozenCtx.clip(to: frozenPath, style: FillStyle(eoFill: true))
        drawIceSlabInterior(
            in: &frozenCtx,
            size: size,
            pillPath: pillPath,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawCracksAndBubbles(
            in: &frozenCtx,
            size: size,
            isDark: isDark,
            isHighContrast: isHighContrast
        )

        // 2. Luminous crystallization crest hugging every advancing unfrozen pocket boundary.
        let edgeIn = smoothstep(0.0, 0.055, rawCreep)
        let edgeOut = 1.0 - smoothstep(0.89, 0.995, rawCreep)
        let crestMaster = edgeIn * edgeOut

        if crestMaster > 0.004 && !pockets.isEmpty {
            let roundStyle = StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
            for (pocketIdx, pocket) in pockets.enumerated() {
                let gapFade = clamp01(Double(pocket.maxGap) / 3.6)
                let crestAlpha = crestMaster * (0.24 + 0.76 * gapFade)
                guard crestAlpha > 0.005 else { continue }

                if isDark {
                    // Subtle dark refraction thickness lip right along the advancing edge
                    var depthStyle = roundStyle
                    depthStyle.lineWidth = 3.6
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0x051320).opacity(0.32 * crestAlpha)),
                        style: depthStyle
                    )

                    // Outer soft ice-cyan halo
                    var outerStyle = roundStyle
                    outerStyle.lineWidth = 5.4
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0x4EAEEB).opacity((isHighContrast ? 0.44 : 0.34) * crestAlpha)),
                        style: outerStyle
                    )

                    // Mid crystalline frost ridge
                    var midStyle = roundStyle
                    midStyle.lineWidth = 2.4
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0xA6E4FF).opacity((isHighContrast ? 0.80 : 0.68) * crestAlpha)),
                        style: midStyle
                    )

                    // Crisp luminous white crystallization leading edge
                    var coreStyle = roundStyle
                    coreStyle.lineWidth = 1.05
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0xF2FBFF).opacity((isHighContrast ? 0.96 : 0.88) * crestAlpha)),
                        style: coreStyle
                    )
                } else {
                    // Light (柔白): Cool glacier depth ridge so the frost crest pops crisply on warm linen
                    var shelfStyle = roundStyle
                    shelfStyle.lineWidth = 4.2
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0x4E9AD0).opacity((isHighContrast ? 0.64 : 0.48) * crestAlpha)),
                        style: shelfStyle
                    )

                    // Mid crystalline cyan-ice ridge
                    var midStyle = roundStyle
                    midStyle.lineWidth = 2.3
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0x8ED1F8).opacity((isHighContrast ? 0.84 : 0.72) * crestAlpha)),
                        style: midStyle
                    )

                    // Sparkling pure-white leading crystal rim
                    var coreStyle = roundStyle
                    coreStyle.lineWidth = 1.05
                    clipped.stroke(
                        pocket.path,
                        with: .color(Color(hex: 0xFFFFFF).opacity((isHighContrast ? 0.98 : 0.94) * crestAlpha)),
                        style: coreStyle
                    )
                }

                // Delicate 1pt crystalline glint specks twinkling softly along the advancing freeze front
                let glintColor = isDark ? Color(hex: 0xEEFAFF) : Color(hex: 0xFFFFFF)
                let strideCount = max(1, pocket.glintPoints.count / 12)
                for i in stride(from: 0, to: pocket.glintPoints.count, by: strideCount) {
                    let pt = pocket.glintPoints[i]
                    let twinkle = 0.45 + 0.55 * sin(rawCreep * 17.0 + Double(i + pocketIdx * 7) * 1.85)
                    let alpha = crestAlpha * twinkle * (isDark ? 0.75 : 0.88)
                    fillFinePixel(
                        in: &clipped,
                        x: snapToRetina(pt.x - 0.5),
                        y: snapToRetina(pt.y - 0.5),
                        width: 1.0,
                        height: 1.0,
                        color: glintColor.opacity(alpha)
                    )
                }
            }
        }

        // 3. Soft final center-seam dissolve mist (`rawCreep 0.88–1.00`) echoing the reference video's
        //    gentle final seal into calm translucent glass.
        if rawCreep > 0.87 && rawCreep < 1.0 {
            let sealProgress = clamp01((rawCreep - 0.87) / 0.13)
            let mistEnv = sin(sealProgress * .pi) * (1.0 - sealProgress * 0.45)
            if mistEnv > 0.01 {
                let seamW = w * CGFloat(0.46 * (1.0 - sealProgress * 0.55))
                let seamH = max(2.2, h * CGFloat(0.14 * (1.0 - sealProgress * 0.5)))
                let seamRect = CGRect(
                    x: (w - seamW) * 0.5,
                    y: (h - seamH) * 0.5,
                    width: seamW,
                    height: seamH
                )
                let mistColor = isDark
                    ? Color(hex: 0x9BDDFC).opacity(0.20 * mistEnv)
                    : Color(hex: 0xFFFFFF).opacity(0.32 * mistEnv)
                clipped.fill(Path(ellipseIn: seamRect), with: .color(mistColor))
            }
        }

        // 4. Top-right frost dendrite + 3-layer frosted perimeter rim locked cleanly over the edges.
        drawTopRightFrostFern(
            in: &clipped,
            size: size,
            bloom: 1.0,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawPerimeterIceRim(
            in: &clipped,
            size: size,
            cornerRadius: cornerRadius,
            intensity: 1.0,
            shimmer: 0.0,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
    }

    private struct UnfrozenPocket {
        let path: Path
        let maxGap: CGFloat
        let glintPoints: [CGPoint]
    }

    /// Deterministic 4-octave stationary crystal noise in `[-1, 1]` used to shape the organic jagged
    /// frost front without per-frame RNG allocations or horizontal swimming.
    private static func frostProfileNoise(x: CGFloat, seed: Double, growth: Double) -> Double {
        let xd = Double(x)
        let n1 = sin(xd * 0.143 + seed * 1.73) * 0.44
        let n2 = sin(xd * 0.331 - seed * 2.91 + 0.85) * 0.27
        let n3 = sin(xd * 0.739 + seed * 2.17 + growth * 0.50) * 0.18
        let n4 = sin(xd * 1.613 - seed * 4.63 - growth * 0.75) * 0.11
        return n1 + n2 + n3 + n4
    }

    /// Computes the remaining unfrozen center pocket(s) as the organic ice sheet creeps inward from
    /// all 4 edges (`rawCreep ∈ [0, 1]`). Naturally produces a jagged undulating horizontal corridor
    /// that pinches off occasional transient mini-pockets near the tips before sealing cleanly at ~0.95.
    private static func computeUnfrozenPockets(size: CGSize, rawCreep: Double) -> [UnfrozenPocket] {
        guard rawCreep < 0.965 else { return [] }
        let w = size.width
        let h = size.height
        let halfH = h * 0.5
        let step: CGFloat = 1.5
        let sampleCount = max(24, Int(ceil(w / step)))

        // Vertical inward advance from top & bottom edges: brisk breakout, steady crawl through the
        // open jagged corridor (`p≈0.72` -> `gap≈15pt`) and narrow center slit (`p≈0.84` -> `gap≈7pt`),
        // pinching off near `rawCreep≈0.88–0.92` and sealing right at `rawCreep≈0.94–0.96`.
        let tY = clamp01(rawCreep / 0.95)
        let creepY = pow(tY, 0.90) * 1.03

        // Left & right cap inward advance (accelerating zip-close so tips stay wide through the
        // corridor phase, narrow to ~46% slit width at `p≈0.84`, and zip shut cleanly at `~0.955`).
        let tCap = clamp01(rawCreep / 0.955)
        let capCurve = pow(tCap, 2.45)
        let leftCapDepth = CGFloat(capCurve) * (w * 0.495)
        let rightCapDepth = CGFloat(min(1.045 * capCurve, 1.0)) * (w * 0.505)
        let capBlend = max(11.0, h * 0.44)

        // Organic jagged ridge amplitude swells cleanly out of the edges and tapers gently as the seam seals
        let ampIn = smoothstep(0.0, 0.14, rawCreep)
        let ampOut = 1.0 - smoothstep(0.84, 0.955, rawCreep) * 0.68
        let noiseAmp = CGFloat(0.8 + 3.4 * ampIn * ampOut) * min(1.15, max(0.80, h / 40.0))

        var topYs = [CGFloat](repeating: 0, count: sampleCount + 1)
        var botYs = [CGFloat](repeating: h, count: sampleCount + 1)
        var xs = [CGFloat](repeating: 0, count: sampleCount + 1)

        let baseY = CGFloat(creepY) * halfH
        for i in 0...sampleCount {
            let x = min(w, CGFloat(i) * step)
            xs[i] = x

            // Mild organic wobble on the left/right cap fronts so the tips look frozen, not circular
            let capWobble = CGFloat(frostProfileNoise(x: x * 0.35 + 17.0, seed: 5.1, growth: rawCreep)) * 5.0
            let leftPushRaw = smoothstep(
                Double(leftCapDepth + capBlend + capWobble),
                Double(leftCapDepth - capBlend * 0.16 + capWobble),
                Double(x)
            )
            let rightPushRaw = smoothstep(
                Double(rightCapDepth + capBlend - capWobble),
                Double(rightCapDepth - capBlend * 0.16 - capWobble),
                Double(w - x)
            )
            let capPush = CGFloat(pow(max(leftPushRaw, rightPushRaw), 1.32)) * (halfH * 0.90)

            let nTop = frostProfileNoise(x: x, seed: 1.0, growth: rawCreep)
            let nBot = frostProfileNoise(x: x + 11.3, seed: 2.8, growth: rawCreep)

            // Light 0.5pt quantization preserves crisp pixel-frost teeth without temporal jitter
            let yT = snapToRetina(max(0.5, baseY + CGFloat(nTop) * noiseAmp + capPush))
            let yB = snapToRetina(min(h - 0.5, (h - baseY) - CGFloat(nBot) * noiseAmp - capPush))
            topYs[i] = yT
            botYs[i] = yB
        }

        // Extract every contiguous horizontal run where `botY - topY > 0.7pt` as a closed organic pocket
        var pockets: [UnfrozenPocket] = []
        var idx = 0
        while idx <= sampleCount {
            if botYs[idx] - topYs[idx] <= 0.7 {
                idx += 1
                continue
            }
            let start = idx
            var maxGap: CGFloat = 0
            while idx <= sampleCount && (botYs[idx] - topYs[idx] > 0.7) {
                maxGap = max(maxGap, botYs[idx] - topYs[idx])
                idx += 1
            }
            let end = idx - 1
            guard end > start else { continue }

            var path = Path()
            var glints: [CGPoint] = []
            glints.reserveCapacity(24)

            // Pinch left tip smoothly to midline
            let leftTipX = start > 0 ? (xs[start - 1] + xs[start]) * 0.5 : xs[start]
            let leftTipY = (topYs[start] + botYs[start]) * 0.5
            path.move(to: CGPoint(x: leftTipX, y: leftTipY))

            for j in start...end {
                let pt = CGPoint(x: xs[j], y: topYs[j])
                path.addLine(to: pt)
                if j % 5 == 0 {
                    glints.append(pt)
                }
            }

            // Pinch right tip smoothly to midline
            let rightTipX = end < sampleCount ? (xs[end] + xs[end + 1]) * 0.5 : xs[end]
            let rightTipY = (topYs[end] + botYs[end]) * 0.5
            path.addLine(to: CGPoint(x: rightTipX, y: rightTipY))

            for j in stride(from: end, through: start, by: -1) {
                let pt = CGPoint(x: xs[j], y: botYs[j])
                path.addLine(to: pt)
                if j % 5 == 2 {
                    glints.append(pt)
                }
            }
            path.closeSubpath()
            pockets.append(UnfrozenPocket(path: path, maxGap: maxGap, glintPoints: glints))
        }
        return pockets
    }

    /// Translucent glacier interior wash + left/right cap bevel thickening + subtle diagonal marbled
    /// frost veins (shared identically between the static `.drawingGroup()` slab and Stage 3 freeze-in).
    private static func drawIceSlabInterior(
        in context: inout GraphicsContext,
        size: CGSize,
        pillPath: Path,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        let w = size.width
        let h = size.height
        let centerAlpha: Double = isDark
            ? (isHighContrast ? 0.64 : 0.52)
            : (isHighContrast ? 0.60 : 0.50)
        let edgeAlpha: Double = isDark
            ? (isHighContrast ? 0.78 : 0.66)
            : (isHighContrast ? 0.76 : 0.66)

        // 1. Translucent vertical glacier wash so unblurred dimmed search icon & prompt stay readable
        let verticalGradient = Gradient(stops: isDark
            ? [
                .init(color: Color(hex: 0x193D5C).opacity(edgeAlpha * 0.95), location: 0.0),
                .init(color: Color(hex: 0x0E2338).opacity(centerAlpha), location: 0.30),
                .init(color: Color(hex: 0x0C1E30).opacity(centerAlpha + 0.02), location: 0.70),
                .init(color: Color(hex: 0x163654).opacity(edgeAlpha), location: 1.0),
            ]
            : [
                .init(color: Color(hex: 0xAEDEF7).opacity(edgeAlpha), location: 0.0),
                .init(color: Color(hex: 0xB6E5FA).opacity(centerAlpha), location: 0.30),
                .init(color: Color(hex: 0xB6E5FA).opacity(centerAlpha + 0.02), location: 0.72),
                .init(color: Color(hex: 0xAEDEF7).opacity(edgeAlpha * 0.98), location: 1.0),
            ])
        context.fill(
            pillPath,
            with: .linearGradient(
                verticalGradient,
                startPoint: CGPoint(x: w * 0.5, y: 0),
                endPoint: CGPoint(x: w * 0.5, y: h)
            )
        )

        // 2. Soft left/right cap bevel thickening
        let capGradient = Gradient(stops: isDark
            ? [
                .init(color: Color(hex: 0x26547C).opacity(0.32), location: 0.0),
                .init(color: .clear, location: 0.14),
                .init(color: .clear, location: 0.86),
                .init(color: Color(hex: 0x26547C).opacity(0.34), location: 1.0),
            ]
            : [
                .init(color: Color(hex: 0x8FC4EB).opacity(0.30), location: 0.0),
                .init(color: .clear, location: 0.14),
                .init(color: .clear, location: 0.86),
                .init(color: Color(hex: 0x8FC4EB).opacity(0.34), location: 1.0),
            ])
        context.fill(
            pillPath,
            with: .linearGradient(
                capGradient,
                startPoint: CGPoint(x: 0, y: h * 0.5),
                endPoint: CGPoint(x: w, y: h * 0.5)
            )
        )

        // 3. Subtle diagonal marbled frost wisps (echoing the reference video's glassy lake-ice depth
        //    while staying ultra-calm so the 0.65× diorama characters & dimmed prompt remain crisp).
        let wispLight = isDark
            ? Color(hex: 0x8AD0FA).opacity(isHighContrast ? 0.10 : 0.07)
            : Color(hex: 0xFFFFFF).opacity(isHighContrast ? 0.26 : 0.20)
        let wispCool = isDark
            ? Color(hex: 0x4E9AD0).opacity(isHighContrast ? 0.09 : 0.06)
            : Color(hex: 0x7DC3EE).opacity(isHighContrast ? 0.16 : 0.11)

        var wisp1 = Path()
        wisp1.move(to: CGPoint(x: w * 0.08, y: h * 0.82))
        wisp1.addCurve(
            to: CGPoint(x: w * 0.44, y: h * 0.18),
            control1: CGPoint(x: w * 0.20, y: h * 0.68),
            control2: CGPoint(x: w * 0.30, y: h * 0.26)
        )
        context.stroke(
            wisp1,
            with: .color(wispLight),
            style: StrokeStyle(lineWidth: h * 0.22, lineCap: .round)
        )

        var wisp2 = Path()
        wisp2.move(to: CGPoint(x: w * 0.38, y: h * 0.86))
        wisp2.addCurve(
            to: CGPoint(x: w * 0.78, y: h * 0.22),
            control1: CGPoint(x: w * 0.52, y: h * 0.72),
            control2: CGPoint(x: w * 0.64, y: h * 0.32)
        )
        context.stroke(
            wisp2,
            with: .color(wispCool),
            style: StrokeStyle(lineWidth: h * 0.26, lineCap: .round)
        )

        var wisp3 = Path()
        wisp3.move(to: CGPoint(x: w * 0.62, y: h * 0.90))
        wisp3.addCurve(
            to: CGPoint(x: w * 0.95, y: h * 0.36),
            control1: CGPoint(x: w * 0.74, y: h * 0.74),
            control2: CGPoint(x: w * 0.84, y: h * 0.48)
        )
        context.stroke(
            wisp3,
            with: .color(wispLight.opacity(0.85)),
            style: StrokeStyle(lineWidth: h * 0.18, lineCap: .round)
        )
    }

    /// Asymmetrical top-right frost mist, `topRightFrostFernSprite`, and delicate edge frost sprigs.
    /// When `bloom < 1.0`, clips to an organically growing radial crystal mask anchored at top-right.
    private static func drawTopRightFrostFern(
        in context: inout GraphicsContext,
        size: CGSize,
        bloom: Double,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        let b = clamp01(bloom)
        guard b > 0.005 else { return }
        let w = size.width
        let h = size.height
        let fernW = CGFloat(topRightFrostFernSprite.width) * finePx

        // Top-right radial frost veil mist
        let mistRadius = max(6.0, CGFloat(easeOutCubic(b)) * 56.0)
        let mistGradient = Gradient(colors: isDark
            ? [
                Color(hex: 0xB4E2FF).opacity((isHighContrast ? 0.24 : 0.17) * b),
                Color(hex: 0x6BB5E8).opacity(0.06 * b),
                .clear,
            ]
            : [
                Color(hex: 0xE6F6FF).opacity((isHighContrast ? 0.56 : 0.44) * b),
                Color(hex: 0xAEDEF7).opacity(0.18 * b),
                .clear,
            ])
        let mistOrigin = CGPoint(x: w, y: 0)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                mistGradient,
                center: mistOrigin,
                startRadius: 2.0,
                endRadius: mistRadius
            )
        )

        var fernCtx = context
        if b < 0.999 {
            // Organic radial crystallization growth mask expanding from the top-right corner
            let maxR = max(fernW + 24.0, h * 1.15)
            let r = CGFloat(easeOutCubic(b)) * maxR
            let origin = CGPoint(x: w - 1.0, y: 1.0)
            var bloomMask = Path()
            let segments = 20
            bloomMask.move(to: origin)
            for i in 0...segments {
                let frac = Double(i) / Double(segments)
                // Sweep from right edge downward (0.5*pi) through bottom-left to top edge (pi)
                let ang = (0.45 + frac * 0.62) * .pi
                let jag = 1.0 + 0.11 * sin(Double(i) * 2.7)
                let pxPt = origin.x + CGFloat(cos(ang)) * r * CGFloat(jag)
                let pyPt = origin.y + CGFloat(sin(ang)) * r * CGFloat(jag)
                bloomMask.addLine(to: CGPoint(x: pxPt, y: pyPt))
            }
            bloomMask.closeSubpath()
            fernCtx.clip(to: bloomMask)
            fernCtx.opacity *= smoothstep(0.0, 0.22, b)
        }

        // Primary asymmetrical top-right corner frost dendrite/fern
        drawFrostSprite(
            topRightFrostFernSprite,
            in: &fernCtx,
            originX: snapToRetina(w - fernW - 2.0),
            originY: 1.5,
            flipX: false,
            flipY: false,
            isDark: isDark,
            isHighContrast: isHighContrast
        )

        // Delicate crystalline sprig along top-right edge extending the fern gracefully
        let sprigHighlight = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF))
            .opacity(isDark ? (isHighContrast ? 0.44 : 0.30) : (isHighContrast ? 0.72 : 0.56))
        let sprigIceBlue = Color(hex: 0x6BB5E8)
            .opacity(isDark ? (isHighContrast ? 0.38 : 0.26) : (isHighContrast ? 0.62 : 0.48))
        let sprigStartX = max(w * 0.68, w - fernW - 14.0)
        drawSteppedPixelCrack(
            in: &fernCtx,
            from: CGPoint(x: w - 3.0, y: 3.0),
            to: CGPoint(x: sprigStartX, y: min(h * 0.34, 13.5)),
            coreColor: sprigIceBlue,
            highlightColor: sprigHighlight,
            seed: 9
        )

        // Secondary delicate frost tuft slightly left of the main fern along the top border
        let secondaryBloom = smoothstep(0.38, 0.94, b)
        if secondaryBloom > 0.02 {
            let tuftAnchorX = max(w * 0.62, w - fernW - 11.0)
            drawSteppedPixelCrack(
                in: &context,
                from: CGPoint(x: tuftAnchorX, y: 1.5),
                to: CGPoint(x: tuftAnchorX - 4.5, y: 7.5),
                coreColor: sprigIceBlue.opacity(0.72 * secondaryBloom),
                highlightColor: sprigHighlight.opacity(0.75 * secondaryBloom),
                seed: 12
            )
            drawSteppedPixelCrack(
                in: &context,
                from: CGPoint(x: tuftAnchorX, y: 1.5),
                to: CGPoint(x: tuftAnchorX + 3.5, y: 6.5),
                coreColor: sprigIceBlue.opacity(0.64 * secondaryBloom),
                highlightColor: sprigHighlight.opacity(0.68 * secondaryBloom),
                seed: 15
            )
        }
    }

    /// 3-layer frosted perimeter rim: layered ~5.5pt soft inner ice bevel gradient (zero blur filter!),
    /// crisp 1pt inset bright specular highlight ring, and crisp 1pt outer ice border.
    private static func drawPerimeterIceRim(
        in context: inout GraphicsContext,
        size: CGSize,
        cornerRadius: CGFloat,
        intensity: Double,
        shimmer: Double,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        let alpha = clamp01(intensity)
        guard alpha > 0.004 else { return }

        let w = size.width
        let h = size.height
        let fullRect = CGRect(origin: .zero, size: size)
        let outerPath = Path(roundedRect: fullRect, cornerRadius: cornerRadius, style: .continuous)

        // Layer 3: Soft ~5.5pt inner ice bevel gradient (5 nested feathered strokes clipped inside pill —
        // reproduces the lush Gaussian bevel glow with 0 CoreAnimation blur overhead!).
        let bevelGradient = Gradient(stops: isDark
            ? [
                .init(color: Color(hex: 0x3E7CAE).opacity((isHighContrast ? 0.72 : 0.56) * alpha), location: 0.0),
                .init(color: Color(hex: 0x26567F).opacity((isHighContrast ? 0.50 : 0.36) * alpha), location: 0.50),
                .init(color: Color(hex: 0x336B97).opacity((isHighContrast ? 0.66 : 0.50) * alpha), location: 1.0),
            ]
            : [
                .init(color: Color(hex: 0x8FC4EB).opacity((isHighContrast ? 0.90 : 0.78) * alpha), location: 0.0),
                .init(color: Color(hex: 0xAEDEF7).opacity((isHighContrast ? 0.70 : 0.56) * alpha), location: 0.50),
                .init(color: Color(hex: 0x8FC4EB).opacity((isHighContrast ? 0.86 : 0.74) * alpha), location: 1.0),
            ])
        let bevelShading = GraphicsContext.Shading.linearGradient(
            bevelGradient,
            startPoint: CGPoint(x: w * 0.5, y: 0),
            endPoint: CGPoint(x: w * 0.5, y: h)
        )

        let bevelPasses: [(lineWidth: CGFloat, opacity: Double)] = [
            (11.5, 0.11),
            (8.6, 0.16),
            (6.0, 0.22),
            (3.8, 0.28),
            (2.0, 0.36),
        ]
        for pass in bevelPasses {
            var passCtx = context
            passCtx.opacity *= pass.opacity
            passCtx.stroke(outerPath, with: bevelShading, lineWidth: pass.lineWidth)
        }

        // Layer 2: Crisp 1pt inset bright specular highlight ring
        let specAlpha = clamp01(alpha * (1.0 + shimmer))
        let insetRect = fullRect.insetBy(dx: 1.5, dy: 1.5)
        let insetPath = Path(
            roundedRect: insetRect,
            cornerRadius: max(1.0, cornerRadius - 1.5),
            style: .continuous
        )
        let specularGradient = Gradient(stops: isDark
            ? [
                .init(color: Color(hex: 0xCBEAFF).opacity((isHighContrast ? 0.72 : 0.52) * specAlpha), location: 0.0),
                .init(color: Color(hex: 0x8EC7F0).opacity((isHighContrast ? 0.44 : 0.28) * specAlpha), location: 0.50),
                .init(color: Color(hex: 0xA8DCFF).opacity((isHighContrast ? 0.60 : 0.42) * specAlpha), location: 1.0),
            ]
            : [
                .init(color: Color(hex: 0xD3E8F9).opacity((isHighContrast ? 0.98 : 0.92) * specAlpha), location: 0.0),
                .init(color: Color(hex: 0xD0E5F5).opacity((isHighContrast ? 0.94 : 0.86) * specAlpha), location: 0.26),
                .init(color: Color(hex: 0xDCF2FF).opacity((isHighContrast ? 0.82 : 0.68) * specAlpha), location: 0.58),
                .init(color: Color(hex: 0xC5EBFF).opacity((isHighContrast ? 0.96 : 0.88) * specAlpha), location: 1.0),
            ])
        context.stroke(
            insetPath,
            with: .linearGradient(
                specularGradient,
                startPoint: CGPoint(x: w * 0.5, y: 0),
                endPoint: CGPoint(x: w * 0.5, y: h)
            ),
            lineWidth: 1.0
        )

        // Layer 1: Crisp 1pt outer ice border (drawn strictly inside clip via 0.5pt inset)
        let borderRect = fullRect.insetBy(dx: 0.5, dy: 0.5)
        let borderPath = Path(
            roundedRect: borderRect,
            cornerRadius: max(1.0, cornerRadius - 0.5),
            style: .continuous
        )
        let borderGradient = Gradient(stops: isDark
            ? [
                .init(color: Color(hex: 0x6EAAD6).opacity((isHighContrast ? 0.96 : 0.82) * alpha), location: 0.0),
                .init(color: Color(hex: 0x558EB9).opacity((isHighContrast ? 0.92 : 0.74) * alpha), location: 0.50),
                .init(color: Color(hex: 0x3D719B).opacity((isHighContrast ? 0.95 : 0.80) * alpha), location: 1.0),
            ]
            : [
                .init(color: Color(hex: 0x6DA9D4).opacity((isHighContrast ? 0.98 : 0.92) * alpha), location: 0.0),
                .init(color: Color(hex: 0x77B4DF).opacity((isHighContrast ? 0.96 : 0.89) * alpha), location: 0.22),
                .init(color: Color(hex: 0x8ABBDE).opacity((isHighContrast ? 0.95 : 0.86) * alpha), location: 0.55),
                .init(color: Color(hex: 0x7FA6C2).opacity((isHighContrast ? 0.98 : 0.92) * alpha), location: 1.0),
            ])
        context.stroke(
            borderPath,
            with: .linearGradient(
                borderGradient,
                startPoint: CGPoint(x: w * 0.5, y: 0),
                endPoint: CGPoint(x: w * 0.5, y: h)
            ),
            lineWidth: 1.0
        )
    }

    /// 4 organic edge-anchored hairline pixel-stepped cracks + 12 trapped air bubbles.
    /// Clipped to the frozen territory during Stage 3 so cracks and bubbles emerge progressively
    /// right behind the advancing frost front!
    private static func drawCracksAndBubbles(
        in context: inout GraphicsContext,
        size: CGSize,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        let w = size.width
        let h = size.height

        // 1. Four organic edge-anchored hairline pixel-stepped cracks (dark ice-blue core + 1px white highlight)
        let coreAlpha: Double = isDark
            ? (isHighContrast ? 0.52 : 0.38)
            : (isHighContrast ? 0.56 : 0.42)
        let hiAlpha: Double = isDark
            ? (isHighContrast ? 0.56 : 0.42)
            : (isHighContrast ? 0.84 : 0.70)
        let crackCore = (isDark ? Color(hex: 0x071524) : Color(hex: 0x4E8BB8)).opacity(coreAlpha)
        let crackHighlight = (isDark ? Color(hex: 0xCBEBFF) : Color(hex: 0xFFFFFF)).opacity(hiAlpha)

        // Crack 1: Left edge hairline curving gently downward
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: 1.5, y: h * 0.62),
            to: CGPoint(x: w * 0.16, y: h * 0.78),
            coreColor: crackCore,
            highlightColor: crackHighlight,
            seed: 1
        )
        // Crack 2: Bottom-left-center hairline angling up into the slab
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.34, y: h - 1.5),
            to: CGPoint(x: w * 0.29, y: h * 0.56),
            coreColor: crackCore.opacity(0.88),
            highlightColor: crackHighlight.opacity(0.88),
            seed: 2
        )
        // Crack 3: Top-right-center hairline descending slightly
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.67, y: 1.5),
            to: CGPoint(x: w * 0.63, y: h * 0.42),
            coreColor: crackCore.opacity(0.84),
            highlightColor: crackHighlight.opacity(0.84),
            seed: 3
        )
        // Crack 4: Bottom-right edge hairline angled inward
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.88, y: h - 1.5),
            to: CGPoint(x: w * 0.80, y: h * 0.64),
            coreColor: crackCore.opacity(0.92),
            highlightColor: crackHighlight.opacity(0.92),
            seed: 4
        )

        // 2. Twelve static trapped air bubbles (1.0–2.4pt white-rimmed specks)
        let bubbleFill = isDark
            ? Color(hex: 0x6BB5E8).opacity(isHighContrast ? 0.28 : 0.18)
            : Color(hex: 0xDCEFFA).opacity(isHighContrast ? 0.54 : 0.40)
        let bubbleRim = isDark
            ? Color(hex: 0xDCF4FF).opacity(isHighContrast ? 0.68 : 0.48)
            : Color(hex: 0xFFFFFF).opacity(isHighContrast ? 0.90 : 0.76)

        for bubble in iceBubbleSeeds {
            let r = min(max(bubble.radius, 0.8), 2.4)
            let bx = snapToRetina(min(max(bubble.xFrac * w, 5.0), w - 5.0))
            let by = snapToRetina(min(max(bubble.yFrac * h, 4.0), h - 4.0))
            let rect = CGRect(x: bx - r * 0.5, y: by - r * 0.5, width: r, height: r)
            context.fill(Path(ellipseIn: rect), with: .color(bubbleFill))
            context.stroke(Path(ellipseIn: rect), with: .color(bubbleRim), lineWidth: 0.6)
            // Crisp specular pinpoint at top-left of bubble
            fillFinePixel(
                in: &context,
                x: snapToRetina(bx - r * 0.28),
                y: snapToRetina(by - r * 0.28),
                width: 0.75,
                height: 0.75,
                color: bubbleRim
            )
        }
    }

    /// Retained helper rendering top-right frost dendrite + 4 cracks + 12 air bubbles.
    static func drawGlassFrostAndCracks(
        in context: inout GraphicsContext,
        size: CGSize,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        guard size.width >= 96, size.height >= 26 else { return }
        drawTopRightFrostFern(
            in: &context,
            size: size,
            bloom: 1.0,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        drawCracksAndBubbles(
            in: &context,
            size: size,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
    }

    // MARK: Scene 0 — Ice Fishing Diegetic Camp, 3-Beat Catch & 6-Stage Freeze-Over (`fishing`, 0–24s)

    private struct FishingCampLayout {
        let width: CGFloat
        let iceBaseY: CGFloat
        let sledParkX: CGFloat
        let tentX: CGFloat
        let anglerFishX: CGFloat
        let drillStandX: CGFloat
        let holeCenterX: CGFloat
        let holeCenterY: CGFloat
        let augerRestX: CGFloat
    }

    private static func makeFishingCampLayout(size: CGSize) -> FishingCampLayout {
        let w = size.width
        let iceBaseY = size.height - 5.0
        let sledParkX = max(8.0, min(w * 0.10, 22.0))
        let tentX = sledParkX + 24.0 * px
        let anglerFishX = min(w - 78.0 * px, tentX + 34.0 * px)
        let holeCenterX = min(w - 30.0 * px, anglerFishX + 34.0 * px)
        // Angler mittens grip auger crank at cols 13–16 of 22px sprite -> align directly onto holeCenterX
        let drillStandX = holeCenterX - 15.0 * px
        let augerRestX = min(w - CGFloat(augerLaidSprite.width) * px - 4.0, holeCenterX + 11.0 * px)
        return FishingCampLayout(
            width: w,
            iceBaseY: iceBaseY,
            sledParkX: sledParkX,
            tentX: tentX,
            anglerFishX: anglerFishX,
            drillStandX: drillStandX,
            holeCenterX: holeCenterX,
            holeCenterY: iceBaseY - 1.5 * px,
            augerRestX: augerRestX
        )
    }

    private static func drawFishingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < activeStoryDuration else { return }
        let layout = makeFishingCampLayout(size: size)

        let drillTick = Int(floor(localT * 8.0)) % max(1, anglerDrillFrames.count)
        let augerSpinTick = Int(floor(localT * 9.5)) % max(1, augerDrillFrames.count)
        let fishWiggleTick = Int(floor(localT * 8.0)) % max(1, leapingFishFrames.count)

        let lineColor = isDark
            ? Color(hex: 0xC8E4F5).opacity(0.68)
            : Color(hex: 0x334D6B).opacity(0.62)

        // 1. Ice Hole Lifecycle:
        //    - Opens smoothly during auger drilling (3.55..4.50s)
        //    - Open dark-navy hole with pixel-white frost rim (4.50..18.20s)
        //    - 6-stage crystalline freeze-over overlapping pack-up (18.20..22.20s -> 0 residual pixels)
        if localT >= 3.55 && localT < 4.50 {
            let drillOpen = clamp01((localT - 3.55) / 0.95)
            drawDrillingIceHoleOpening(
                in: &context,
                centerX: layout.holeCenterX,
                centerY: layout.holeCenterY,
                progress: drillOpen,
                localT: localT,
                isDark: isDark
            )
        } else if localT >= 4.50 && localT < 18.20 {
            drawPixelIceHole(
                in: &context,
                centerX: layout.holeCenterX,
                centerY: layout.holeCenterY,
                alpha: 1.0,
                localT: localT,
                isDark: isDark
            )
        } else if localT >= 18.20 && localT < 22.20 {
            drawCrystallineFreezeOverHole(
                in: &context,
                centerX: layout.holeCenterX,
                centerY: layout.holeCenterY,
                freezeElapsed: localT - 18.20,
                isDark: isDark
            )
        }

        // 2. Tent & Warm Amber Lantern Glow Spill on Ice (100% diegetic pitch & stepped collapse!)
        drawFishingTentAndLantern(in: &context, layout: layout, localT: localT, isDark: isDark)

        // 3. Parked Wooden Sled (when not actively being dragged on entrance/exit)
        if localT >= 1.80 && localT < 20.70 {
            let sledLoaded = (localT < 2.25) || (localT >= 20.15)
            let sledSprite = sledLoaded ? woodenSledLoadedSprite : woodenSledEmptySprite
            let sledW = CGFloat(sledSprite.width) * px
            let sledH = CGFloat(sledSprite.height) * px
            let sledY = layout.iceBaseY - sledH
            // Subtle damped settle rock when sled parks at 1.80s, and soft load-drop squash when tent loads at 20.15s
            var sledPhysics = ActorPhysicsTransform.identity
            if localT < 2.25 {
                let settle = dampedSpring(elapsed: localT - 1.80, damping: 8.5, omega: 18.0)
                sledPhysics.tiltAngle = settle * 0.032
            } else if localT >= 20.15 && localT < 20.65 {
                sledPhysics = landingSquash(elapsed: localT - 20.15, strength: 0.08, damping: 10.0, omega: 20.0)
            }
            drawContactShadow(in: &context, centerX: layout.sledParkX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48 * sledPhysics.scaleX, isDark: isDark)
            drawIceReflection(sledSprite, in: &context, originX: layout.sledParkX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: sledPhysics.scaleX, scaleY: sledPhysics.scaleY, tiltAngle: sledPhysics.tiltAngle)
            drawSprite(sledSprite, in: &context, originX: layout.sledParkX, originY: sledY, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: sledPhysics.scaleX, scaleY: sledPhysics.scaleY, tiltAngle: sledPhysics.tiltAngle)
        }

        // 4. Laid Auger Beside Ice Hole (present strictly between laying down at 4.50s and picking up at 17.25s)
        if localT >= 4.50 && localT < 17.25 {
            let augW = CGFloat(augerLaidSprite.width) * px
            let augH = CGFloat(augerLaidSprite.height) * px
            let augY = layout.iceBaseY - augH
            let settle = localT < 4.95 ? landingSquash(elapsed: localT - 4.50, strength: 0.07, damping: 11.0, omega: 22.0) : .identity
            drawContactShadow(in: &context, centerX: layout.augerRestX + augW * 0.5, baselineY: layout.iceBaseY, radiusX: augW * 0.46, isDark: isDark)
            drawIceReflection(augerLaidSprite, in: &context, originX: layout.augerRestX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: settle.scaleX, scaleY: settle.scaleY, tiltAngle: settle.tiltAngle)
            drawSprite(augerLaidSprite, in: &context, originX: layout.augerRestX, originY: augY, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: settle.scaleX, scaleY: settle.scaleY, tiltAngle: settle.tiltAngle)
        }

        // 5. Angler Choreography + Dragged Sled / Spinning Auger / Fishing Rod & 3-Beat Ballistic Catch
        if localT < 1.80 {
            // Enter from Left edge dragging loaded sled with rhythmic pull-surge inertia & slack-to-taut catenary tow rope
            let norm = clamp01(localT / 1.80)
            let u = easeOutCubic(norm)
            let speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            let pullPhase = u * 5.0
            let pullIdx = coupledStrideIndex(u: u, cycles: 5.0, frameCount: anglerPullSledFrames.count, speed: speed)
            let bob = strideMicroBob(u: norm, stridePhase: pullPhase)
            let moveEnv = sin(norm * .pi)
            let haulEffort = max(0.0, 1.0 - norm * 1.12)

            let sledW = CGFloat(woodenSledLoadedSprite.width) * px
            let sledH = CGFloat(woodenSledLoadedSprite.height) * px
            let baseSledX = lerpCG(-sledW - 26.0 * px, layout.sledParkX, u)
            // Sled trails with subtle inertia surge synced to angler footsteps, then coasts smoothly into park (`0` at norm=1!)
            let surgeLag = CGFloat(sin(pullPhase * 2.0 * .pi - 0.85) * 0.72 * moveEnv) * px
            let coastGlide = CGFloat(sin(clamp01((norm - 0.62) / 0.38) * .pi) * 1.05) * px
            let sledX = baseSledX + surgeLag + coastGlide
            let sledY = layout.iceBaseY - sledH
            let anglerX = baseSledX + sledW + 2.0 * px
            let anglerSprite = anglerPullSledFrames[pullIdx]
            let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px - bob

            // Dynamic forward lean into heavy haul resistance + rhythmic breathing heave + stride compression
            let heavePulse = sin(pullPhase * 2.0 * .pi) * moveEnv
            let anglerPhysics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.045 * haulEffort + 0.028 * heavePulse),
                scaleY: CGFloat(1.0 - 0.045 * haulEffort - 0.028 * heavePulse),
                tiltAngle: (0.17 * haulEffort + 0.036 * heavePulse)
            ).composed(with: idleBreathing(time: localT, amplitude: 0.012))

            // Tow rope snaps taut during active haul and droops into a natural catenary curve as sled coasts to a stop
            let ropeTension = clamp01(haulEffort * 1.45 - Double(coastGlide / (1.4 * px)) * 0.45)
            let ropeSag = CGFloat((1.0 - ropeTension) * 2.6 + 0.25) * px
            let sledTilt = Double(heavePulse) * 0.022
            drawCatenaryLine(
                in: &context,
                from: CGPoint(x: sledX + sledW - 2.0 * px, y: layout.iceBaseY - 3.5 * px),
                to: CGPoint(x: anglerX + 0.8 * px, y: anglerY + 16.5 * px),
                sag: ropeSag,
                color: lineColor
            )
            drawContactShadow(in: &context, centerX: sledX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48, isDark: isDark)
            drawIceReflection(woodenSledLoadedSprite, in: &context, originX: sledX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark, tiltAngle: sledTilt)
            drawSprite(woodenSledLoadedSprite, in: &context, originX: sledX, originY: sledY, maxWidth: layout.width, flipX: false, isDark: isDark, tiltAngle: sledTilt)

            drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark, physics: anglerPhysics)
        } else if localT < 3.10 {
            // Unload bundle from sled (1.80..2.25s) & pitch tent with effort heave (2.25..3.10s)
            let norm = clamp01((localT - 1.80) / 0.45)
            let u = easeInOutCubic(norm)
            let speed = localT < 2.25 ? (1.2 * sin(norm * .pi)) : 0.0
            let carryPhase = u * 2.5
            let carryIdx = coupledStrideIndex(u: u, cycles: 2.5, frameCount: anglerCarryBundleFrames.count, speed: max(0.30, speed))
            let bob = localT < 2.25 ? strideMicroBob(u: norm, stridePhase: carryPhase) : 0
            let anglerX = lerpCG(layout.sledParkX + 20.0 * px, layout.tentX + 16.0 * px, u)
            let sprite = localT < 2.25
                ? anglerCarryBundleFrames[carryIdx]
                : anglerCrouchSprite
            let flipX = localT >= 2.25

            let physics: ActorPhysicsTransform
            if localT < 2.25 {
                let env = sin(norm * .pi)
                physics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.045 * env),
                    scaleY: CGFloat(1.0 - 0.045 * env),
                    tiltAngle: 0.11 * env
                ).composed(with: strideSquash(u: norm, stridePhase: carryPhase, strength: 0.024))
            } else {
                // Rhythmic tent-pitching squat & effort rock synced to tent pop-up at 2.55s & 2.85s
                let pitchU = clamp01((localT - 2.25) / 0.85)
                let env = sin(pitchU * .pi)
                let heave = sin(pitchU * 3.0 * .pi)
                physics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.055 * env + 0.03 * heave * env),
                    scaleY: CGFloat(1.0 - 0.055 * env - 0.03 * heave * env),
                    tiltAngle: -0.09 * env - 0.045 * heave * env
                ).composed(with: idleBreathing(time: localT))
            }
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: flipX, isDark: isDark, physics: physics)
        } else if localT < 3.55 {
            // Walk right to drill position with velocity-derived lean & stride squash
            let norm = clamp01((localT - 3.10) / 0.45)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 2.5
            let walkIdx = coupledStrideIndex(u: u, cycles: 2.5, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.tentX + 16.0 * px, layout.drillStandX, u)
            let env = sin(norm * .pi)
            let physics = ActorPhysicsTransform(
                scaleX: 1.0,
                scaleY: 1.0,
                tiltAngle: 0.095 * env
            ).composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark, physics: physics)
        } else if localT < 4.50 {
            // Auger Drill: brief anticipation wind-up -> dynamic forward torque lean + rhythmic downward heave!
            let drillPhase = localT - 3.55
            let drillU = clamp01(drillPhase / 0.95)
            let env = sin(drillU * .pi)
            let jitterX = CGFloat(sin(drillPhase * 32.0) * 0.45 * env) * px
            let heaveWave = (0.5 - 0.5 * cos(drillPhase * 14.0)) * env
            let torsoHeave = CGFloat(heaveWave * 0.65) * px
            let anglerSprite = anglerDrillFrames[drillTick]
            let augerSprite = augerDrillFrames[augerSpinTick]
            let augerW = CGFloat(augerSprite.width) * px
            let augerH = CGFloat(augerSprite.height) * px
            let augerX = layout.holeCenterX - augerW * 0.5 + jitterX
            let augerY = layout.iceBaseY - augerH + 1.5 * px + torsoHeave * 0.45

            // Brief anticipation crouch/brace before leaning into heavy ice-drilling torque
            let windUp = drillPhase < 0.14
                ? anticipationCrouch(norm: drillPhase / 0.14, squash: 0.065, leanBack: 0.07, facingRight: true)
                : .identity
            let drillEffort = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.058 * heaveWave),
                scaleY: CGFloat(1.0 - 0.058 * heaveWave),
                tiltAngle: (0.145 * env + 0.042 * sin(drillPhase * 14.0) * env)
            )
            let augerWobble = sin(drillPhase * 24.0) * 0.038 * env

            drawGroundedActor(anglerSprite, in: &context, x: layout.drillStandX + jitterX, baselineY: layout.iceBaseY, hop: torsoHeave * 0.65, maxWidth: layout.width, flipX: false, isDark: isDark, physics: windUp.composed(with: drillEffort))
            drawSprite(augerSprite, in: &context, originX: augerX, originY: augerY, maxWidth: layout.width, flipX: false, isDark: isDark, tiltAngle: augerWobble)
            drawAugerSnowSprayRing(
                in: &context,
                centerX: layout.holeCenterX,
                baselineY: layout.iceBaseY - 1.0 * px,
                phase: drillPhase,
                isDark: isDark
            )
        } else if localT < 5.10 {
            // Step smoothly left from hole to casting spot with smooth turnaround banking
            let norm = clamp01((localT - 4.50) / 0.60)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 3.5
            let walkIdx = coupledStrideIndex(u: u, cycles: 3.5, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.drillStandX, layout.anglerFishX, u)
            let env = sin(norm * .pi)
            let physics = ActorPhysicsTransform(
                scaleX: 1.0,
                scaleY: 1.0,
                tiltAngle: -0.095 * env
            ).composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: u < 0.78, isDark: isDark, physics: physics)
        } else if localT < 16.60 {
            // Cast (5.10..5.68s), Damped Buoyancy Idle (5.68..8.60s), 3-Beat Ballistic Catch (8.60..12.95s), Calm Resume (12.95..16.60s)
            drawFishingActivePhase(
                in: &context,
                layout: layout,
                localT: localT,
                lineColor: lineColor,
                fishWiggleTick: fishWiggleTick,
                isDark: isDark
            )
        } else if localT < 17.30 {
            // Stow rod & walk right to pick up laid auger (ends with crouch anticipation)
            let norm = clamp01((localT - 16.60) / 0.70)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 4.0
            let walkIdx = coupledStrideIndex(u: u, cycles: 4.0, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = localT >= 17.05 ? 0 : strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.anglerFishX, layout.augerRestX - 12.0 * px, u)
            let sprite = localT >= 17.05 ? anglerCrouchSprite : anglerWalkEmptyFrames[walkIdx]
            let physics: ActorPhysicsTransform
            if localT >= 17.05 {
                let cNorm = clamp01((localT - 17.05) / 0.25)
                physics = anticipationCrouch(norm: cNorm, squash: 0.065, leanBack: -0.08, facingRight: true)
            } else {
                physics = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: 0.095 * sin(norm * .pi))
                    .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            }
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark, physics: physics)
        } else if localT < 18.25 {
            // Carry auger left around tent to sled (heavy carry lean & load squash)
            let norm = clamp01((localT - 17.30) / 0.95)
            let u = easeInOutCubic(norm)
            let carryPhase = u * 5.5
            let carryIdx = coupledStrideIndex(u: u, cycles: 5.5, frameCount: anglerCarryBundleFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: carryPhase)
            let anglerX = lerpCG(layout.augerRestX - 12.0 * px, layout.sledParkX + 16.0 * px, u)
            let env = sin(norm * .pi)
            let physics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.042 * env),
                scaleY: CGFloat(1.0 - 0.042 * env),
                tiltAngle: -0.115 * env
            ).composed(with: strideSquash(u: norm, stridePhase: carryPhase, strength: 0.024))
            drawGroundedActor(anglerCarryBundleFrames[carryIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark, physics: physics)
        } else if localT < 19.65 {
            // Walk back to tent (18.25..18.60s) & collapse tent with effort squats (18.60..19.65s)
            let norm = clamp01((localT - 18.25) / 0.35)
            let walkU = easeInOutCubic(norm)
            let walkPhase = walkU * 2.0
            let walkIdx = coupledStrideIndex(u: walkU, cycles: 2.0, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = localT < 18.60 ? strideMicroBob(u: norm, stridePhase: walkPhase) : 0
            let anglerX = lerpCG(layout.sledParkX + 16.0 * px, layout.tentX + 14.0 * px, walkU)
            let sprite = localT < 18.60 ? anglerWalkEmptyFrames[walkIdx] : anglerCrouchSprite
            let flipX = localT >= 18.60
            let physics: ActorPhysicsTransform
            if localT < 18.60 {
                physics = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: 0.085 * sin(norm * .pi))
                    .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            } else {
                let cu = clamp01((localT - 18.60) / 1.05)
                let env = sin(cu * .pi)
                let pulse = sin(cu * 4.0 * .pi) * env
                physics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.055 * env + 0.03 * pulse),
                    scaleY: CGFloat(1.0 - 0.055 * env - 0.03 * pulse),
                    tiltAngle: -0.095 * env - 0.04 * pulse
                ).composed(with: idleBreathing(time: localT))
            }
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: flipX, isDark: isDark, physics: physics)
        } else if localT < 20.15 {
            // Carry rolled tent bundle left from tentX + 14*px to right of sled & load onto sled
            let norm = clamp01((localT - 19.65) / 0.50)
            let u = easeInOutCubic(norm)
            let carryPhase = u * 3.0
            let carryIdx = coupledStrideIndex(u: u, cycles: 3.0, frameCount: anglerCarryBundleFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: carryPhase)
            let anglerX = lerpCG(layout.tentX + 14.0 * px, layout.sledParkX + 16.0 * px, u)
            let env = sin(norm * .pi)
            let physics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.045 * env),
                scaleY: CGFloat(1.0 - 0.045 * env),
                tiltAngle: -0.11 * env
            ).composed(with: strideSquash(u: norm, stridePhase: carryPhase, strength: 0.024))
            drawGroundedActor(anglerCarryBundleFrames[carryIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark, physics: physics)
        } else if localT < 20.70 {
            // Smooth 0.55s walk-around-sled sub-phase from right of sled to left tow position
            let norm = clamp01((localT - 20.15) / 0.55)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 3.2
            let walkIdx = coupledStrideIndex(u: u, cycles: 3.2, frameCount: anglerWalkEmptyFrames.count, speed: max(0.35, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerW = CGFloat(anglerPullSledFrames[0].width) * px
            let towStartX = layout.sledParkX - anglerW - 2.0 * px
            let anglerX = lerpCG(layout.sledParkX + 16.0 * px, towStartX, u)
            let stepAroundY = layout.iceBaseY + CGFloat(sin(norm * .pi) * 1.4) * px
            let physics = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: -0.09 * sin(norm * .pi))
                .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: stepAroundY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark, physics: physics)
        } else if localT < 22.15 {
            // Drag loaded sled smoothly off LEFT edge: static-friction breakaway anticipation -> taut tow rope -> rhythmic haul surge!
            let norm = clamp01((localT - 20.70) / 1.45)
            let u = easeInCubic(norm)
            let speed = 0.25 + 1.05 * norm * norm
            let pullPhase = u * 4.5
            let pullIdx = coupledStrideIndex(u: u, cycles: 4.5, frameCount: anglerPullSledFrames.count, speed: speed)
            let bob = strideMicroBob(u: norm, stridePhase: pullPhase)

            let sledW = CGFloat(woodenSledLoadedSprite.width) * px
            let sledH = CGFloat(woodenSledLoadedSprite.height) * px
            let anglerSprite = anglerPullSledFrames[pullIdx]
            let anglerW = CGFloat(anglerSprite.width) * px
            let towStartX = layout.sledParkX - anglerW - 2.0 * px
            let anglerX = lerpCG(towStartX, -anglerW - sledW - 14.0 * px, u)
            // Sled resists briefly under static ice friction (20.70..20.84s) before breaking free & surging behind angler
            let sledBreakawayNorm = clamp01((localT - 20.79) / 1.36)
            let sledU = easeInCubic(sledBreakawayNorm)
            let surgeEnv = sin(sledBreakawayNorm * .pi)
            let surge = CGFloat(sin(pullPhase * 2.0 * .pi - 0.75) * 0.65 * surgeEnv) * px
            let sledX = lerpCG(layout.sledParkX, -sledW - 12.0 * px, sledU) + surge
            let sledY = layout.iceBaseY - sledH
            let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px - bob

            // Anticipation brace into heavy load (0..0.18s) blending smoothly into sustained leftward haul lean + heave
            let rampIn = easeOutCubic(clamp01((localT - 20.70) / 0.22))
            let heavePulse = sin(pullPhase * 2.0 * .pi) * rampIn
            let breakawaySquash = localT < 20.92
                ? anticipationCrouch(norm: (localT - 20.70) / 0.22, squash: 0.075, leanBack: 0.0, facingRight: false)
                : .identity
            let anglerPhysics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.042 * rampIn + 0.028 * heavePulse),
                scaleY: CGFloat(1.0 - 0.042 * rampIn - 0.028 * heavePulse),
                tiltAngle: -(0.19 * rampIn + 0.038 * heavePulse)
            ).composed(with: breakawaySquash)

            // Tow rope starts slack at 20.70s and snaps taut as angler leans into static friction!
            let ropeTension = easeOutCubic(clamp01((localT - 20.70) / 0.18))
            let ropeSag = CGFloat((1.0 - ropeTension) * 2.5 + 0.20) * px
            let sledTilt = -Double(heavePulse) * 0.022
            drawCatenaryLine(
                in: &context,
                from: CGPoint(x: anglerX + anglerW - 0.8 * px, y: anglerY + 16.5 * px),
                to: CGPoint(x: sledX + 2.0 * px, y: layout.iceBaseY - 3.5 * px),
                sag: ropeSag,
                color: lineColor
            )
            drawContactShadow(in: &context, centerX: sledX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48, isDark: isDark)
            drawIceReflection(woodenSledLoadedSprite, in: &context, originX: sledX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: true, isDark: isDark, tiltAngle: sledTilt)
            drawSprite(woodenSledLoadedSprite, in: &context, originX: sledX, originY: sledY, maxWidth: layout.width, flipX: true, isDark: isDark, tiltAngle: sledTilt)

            drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark, physics: anglerPhysics)
        }
    }

    private static func drawFishingTentAndLantern(
        in context: inout GraphicsContext,
        layout: FishingCampLayout,
        localT: Double,
        isDark: Bool
    ) {
        // Tent is on the sled before 2.25s and picked up by angler at 19.65s!
        guard localT >= 2.25 && localT < 19.65 else { return }

        let tentSprite: PixelSprite
        let lanternActive: Bool
        var tentPhysics = ActorPhysicsTransform.identity
        if localT < 2.55 {
            tentSprite = fishingTentFlatBundleSprite
            lanternActive = false
            tentPhysics = landingSquash(elapsed: localT - 2.25, strength: 0.09, damping: 10.0, omega: 20.0)
        } else if localT < 2.85 {
            tentSprite = fishingTentHalfCollapsedSprite
            lanternActive = false
            // Springy pop-up overshoot as tent frame unfolds
            let pop = dampedSpring(elapsed: localT - 2.55, damping: 9.5, omega: 22.0)
            tentPhysics = ActorPhysicsTransform(scaleX: CGFloat(1.0 - 0.08 * pop), scaleY: CGFloat(1.0 + 0.09 * pop), tiltAngle: 0)
        } else if localT < 18.65 {
            tentSprite = fishingTentPitchedSprite
            lanternActive = true
            if localT < 3.40 {
                let pop = dampedSpring(elapsed: localT - 2.85, damping: 8.5, omega: 20.0)
                tentPhysics = ActorPhysicsTransform(scaleX: CGFloat(1.0 - 0.075 * pop), scaleY: CGFloat(1.0 + 0.085 * pop), tiltAngle: 0)
            }
        } else if localT < 19.15 {
            tentSprite = fishingTentHalfCollapsedSprite
            lanternActive = false
            tentPhysics = landingSquash(elapsed: localT - 18.65, strength: 0.11, damping: 9.5, omega: 19.0)
        } else {
            tentSprite = fishingTentFlatBundleSprite
            lanternActive = false
            tentPhysics = landingSquash(elapsed: localT - 19.15, strength: 0.11, damping: 10.0, omega: 20.0)
        }

        let tw = CGFloat(tentSprite.width) * px
        let th = CGFloat(tentSprite.height) * px
        let drawX = layout.tentX + (CGFloat(fishingTentPitchedSprite.width) * px - tw) * 0.5
        let drawY = layout.iceBaseY - th

        // Warm amber lantern glow spill on the ice beside the pitched tent doorway!
        if lanternActive {
            let warmUp = easeOutCubic(clamp01((localT - 2.85) / 0.45))
            drawWarmLanternGlow(
                in: &context,
                centerX: drawX + tw * 0.54,
                baselineY: layout.iceBaseY - 0.5 * px,
                intensity: warmUp,
                time: localT,
                isDark: isDark
            )
        }

        drawContactShadow(in: &context, centerX: drawX + tw * 0.5, baselineY: layout.iceBaseY, radiusX: tw * 0.48 * tentPhysics.scaleX, isDark: isDark)
        drawIceReflection(tentSprite, in: &context, originX: drawX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: tentPhysics.scaleX, scaleY: tentPhysics.scaleY, tiltAngle: tentPhysics.tiltAngle)
        drawSprite(tentSprite, in: &context, originX: drawX, originY: drawY, maxWidth: layout.width, flipX: false, isDark: isDark, scaleX: tentPhysics.scaleX, scaleY: tentPhysics.scaleY, tiltAngle: tentPhysics.tiltAngle)

        // Tiny white snow-dust puffs on stepped tent pitch & collapse transitions!
        if localT >= 2.55 && localT < 3.05 {
            drawSnowDustPuff(in: &context, centerX: drawX + tw * 0.5, baselineY: layout.iceBaseY - 2.0 * px, progress: (localT - 2.55) / 0.50, isDark: isDark)
        }
        if localT >= 18.65 && localT < 19.15 {
            drawSnowDustPuff(in: &context, centerX: drawX + tw * 0.5, baselineY: layout.iceBaseY - 2.0 * px, progress: (localT - 18.65) / 0.50, isDark: isDark)
        }
        if localT >= 19.15 && localT < 19.65 {
            drawSnowDustPuff(in: &context, centerX: drawX + tw * 0.5, baselineY: layout.iceBaseY - 1.5 * px, progress: (localT - 19.15) / 0.50, isDark: isDark)
        }
    }

    private static func drawFishingActivePhase(
        in context: inout GraphicsContext,
        layout: FishingCampLayout,
        localT: Double,
        lineColor: Color,
        fishWiggleTick: Int,
        isDark: Bool
    ) {
        let isSwingUp = localT >= 5.10 && localT < 5.32
        let isBeat1 = localT >= 8.60 && localT < 10.15
        let isBeat2 = localT >= 10.30 && localT < 11.75
        let isBeat3 = localT >= 11.90 && localT < 12.95

        // Smooth continuous sinusoidal rod breath synced softly to calm water ripples
        let calmBob = CGFloat(sin(localT * 3.2 - 0.4) * 0.55) * px

        let anglerSprite: PixelSprite
        let rodTipOffsetX: CGFloat
        let rodTipOffsetY: CGFloat
        if isSwingUp {
            anglerSprite = anglerReelSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = 2.0 * px
        } else if isBeat1 && localT < 9.35 {
            anglerSprite = anglerReelSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = 2.0 * px
        } else if isBeat2 && localT < 11.05 {
            anglerSprite = (localT < 10.58) ? anglerTugHardSprite : anglerReelSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = (localT < 10.58 ? 4.0 : 2.0) * px
        } else if isBeat3 && localT < 12.50 {
            anglerSprite = anglerTugHardSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = 4.0 * px
        } else {
            anglerSprite = anglerCastSprite
            rodTipOffsetX = 22.5 * px
            rodTipOffsetY = 5.5 * px + calmBob
        }

        // Physical anticipation, recoil, heavy-load lean, rod-flex load, and living idle breathing!
        var anglerPhysics = idleBreathing(time: localT, amplitude: 0.015)
        var rodFlexLoad: Double = 0.0 // 0 = relaxed rod tip, 1 = heavy downward bend toward hole
        var tugStrainX: CGFloat = 0

        if localT < 5.32 {
            // Backswing cast anticipation crouch & lean back
            let cNorm = clamp01((localT - 5.10) / 0.22)
            anglerPhysics = anglerPhysics.composed(with: anticipationCrouch(norm: cNorm, squash: 0.075, leanBack: 0.16, facingRight: true))
            rodFlexLoad = 0.22 * sin(cNorm * .pi)
        } else if localT < 5.68 {
            // Forward cast whip follow-through & damped spring settle
            let dt = localT - 5.32
            let whip = dampedSpring(elapsed: dt, damping: 8.5, omega: 16.0)
            let stretch = sin(clamp01(dt / 0.16) * .pi) * 0.05
            anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                scaleX: CGFloat(1.0 - stretch),
                scaleY: CGFloat(1.0 + stretch),
                tiltAngle: 0.14 * whip
            ))
            rodFlexLoad = 0.35 * max(0, whip)
        } else if isBeat1 {
            if localT < 8.80 {
                // Bite tug pulls angler slightly forward, then quick anticipation crouch before setting the hook
                let bNorm = clamp01((localT - 8.60) / 0.20)
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.07 * sin(bNorm * .pi)),
                    scaleY: CGFloat(1.0 - 0.07 * sin(bNorm * .pi)),
                    tiltAngle: 0.08 * sin(bNorm * .pi)
                ))
                rodFlexLoad = 0.72 * sin(bNorm * .pi * 0.5)
            } else {
                // Hook-set backward heave + damped recovery settle
                let dt = localT - 8.80
                let yank = dampedSpring(elapsed: dt, damping: 4.2, omega: 9.0)
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.045 * max(0, yank)),
                    scaleY: CGFloat(1.0 - 0.045 * max(0, yank)),
                    tiltAngle: -0.17 * yank
                ))
                rodFlexLoad = max(0, 0.85 * exp(-dt * 2.2))
            }
        } else if isBeat2 {
            if localT < 10.58 {
                // Heavy boot snag: deep backward counter-lean against resistance force + rhythmic heave
                let env = sin(clamp01((localT - 10.30) / 0.28) * .pi)
                let pulse = sin(localT * 26.0) * env
                tugStrainX = CGFloat((pulse * 0.65 - 0.85) * env) * px
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.08 * env + 0.025 * pulse),
                    scaleY: CGFloat(1.0 - 0.08 * env - 0.025 * pulse),
                    tiltAngle: -(0.22 * env + 0.04 * pulse)
                ))
                rodFlexLoad = 1.0 * env
            } else {
                // Boot pops free -> backward recoil settle via damped spring
                let dt = localT - 10.58
                let recoil = dampedSpring(elapsed: dt, damping: 5.0, omega: 11.0)
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.04 * abs(recoil)),
                    scaleY: CGFloat(1.0 - 0.04 * abs(recoil)),
                    tiltAngle: -0.14 * recoil
                ))
                rodFlexLoad = max(0, 0.55 * exp(-dt * 2.6))
            }
        } else if isBeat3 {
            if localT < 12.35 {
                let env = sin(clamp01((localT - 11.90) / 0.45) * .pi)
                let pulse = sin(localT * 28.0) * env
                tugStrainX = CGFloat((pulse * 0.55 - 0.70) * env) * px
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.06 * env),
                    scaleY: CGFloat(1.0 - 0.06 * env),
                    tiltAngle: -(0.16 * env + 0.03 * pulse)
                ))
                rodFlexLoad = 0.78 * env
            } else {
                let dt = localT - 12.35
                let settle = dampedSpring(elapsed: dt, damping: 6.5, omega: 13.0)
                anglerPhysics = anglerPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: 1.0,
                    scaleY: 1.0,
                    tiltAngle: -0.09 * settle
                ))
                rodFlexLoad = max(0, 0.32 * exp(-dt * 4.0))
            }
        } else {
            // Gentle living sway while calmly watching the buoyant bobber
            anglerPhysics.tiltAngle += sin(localT * 1.45) * 0.016
        }

        let anglerX = layout.anglerFishX + tugStrainX
        let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px
        let spriteW = CGFloat(anglerSprite.width) * px
        let spriteH = CGFloat(anglerSprite.height) * px
        // Compute rod tip rotated around foot pivot so fishing line stays glued to the flexed rod tip!
        let localTipX = (rodTipOffsetX - spriteW * 0.5) * anglerPhysics.scaleX
        let localTipY = (rodTipOffsetY - spriteH) * anglerPhysics.scaleY
        let cosT = CGFloat(cos(anglerPhysics.tiltAngle))
        let sinT = CGFloat(sin(anglerPhysics.tiltAngle))
        let rotTipX = anglerX + spriteW * 0.5 + localTipX * cosT - localTipY * sinT
        let rotTipY = layout.iceBaseY + localTipX * sinT + localTipY * cosT
        let rodFlexDrop = CGFloat(rodFlexLoad) * 3.4 * px
        let rodFlexForward = CGFloat(rodFlexLoad) * 2.2 * px
        let rodTip = CGPoint(x: rotTipX + rodFlexForward, y: rotTipY + rodFlexDrop)

        drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: 0, maxWidth: layout.width, flipX: false, isDark: isDark, physics: anglerPhysics)

        // Subtle curved rod-flex extension tip bending under bite/haul tension
        if rodFlexLoad > 0.08 {
            let rodWoodColor = isDark ? Color(hex: 0xD7AE7B).opacity(0.85) : Color(hex: 0x734E33).opacity(0.85)
            drawCatenaryLine(
                in: &context,
                from: CGPoint(x: rotTipX - 1.2 * px, y: rotTipY + 0.2 * px),
                to: rodTip,
                sag: -CGFloat(rodFlexLoad) * 0.85 * px,
                color: rodWoodColor,
                lineWidth: animPx * 1.1
            )
        }

        // Casting ballistic gravity arc (5.32..5.68s)
        if localT < 5.68 {
            let castU = clamp01((localT - 5.32) / 0.36)
            let target = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY - 0.5 * px)
            // Horizontal travel with slight air drag + true gravity arc `v0*t - 0.5*g*t²`
            let horizU = easeOutCubic(castU)
            let bx = lerpCG(rodTip.x, target.x, horizU)
            let by = lerpCG(rodTip.y, target.y, castU) - parabolicArc(castU, peak: 6.2 * px)
            let bobberPt = CGPoint(x: bx, y: by)
            drawCatenaryLine(in: &context, from: rodTip, to: bobberPt, sag: CGFloat(1.0 - castU) * 1.2 * px, color: lineColor)
            drawRedBobber(in: &context, at: bobberPt)
            return
        }

        // Beat 1 (8.60..10.15s): Silver fish true gravity arc (`v0*t - 0.5*g*t²`) with velocity-tangent pitch (`atan2(vy, vx)`)!
        if isBeat1 {
            if localT < 8.80 {
                let dip = CGFloat(1.8 + sin((localT - 8.60) * 40.0) * 1.1) * px
                let pt = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY + dip)
                drawCatenaryLine(in: &context, from: rodTip, to: pt, sag: 0, color: lineColor)
                drawRedBobber(in: &context, at: pt)
            } else {
                let u = clamp01((localT - 8.80) / 1.30)
                let peak: CGFloat = 15.8 * px
                let fishX = layout.holeCenterX - CGFloat(sin(u * .pi) * 6.0) * px
                let fishY = layout.holeCenterY - 1.0 * px - parabolicArc(u, peak: peak)
                // Analytic velocity vector `(dx/du, dy/du)` for true velocity-tangent pitch angle!
                let dx = -Double(6.0 * px) * .pi * cos(u * .pi)
                let dy = -Double(4.0 * peak) * (1.0 - 2.0 * u)
                let tangentPitch = atan2(dy, max(abs(dx), 14.0 * Double(px))) * 0.72
                let flightStretch = 0.06 * abs(1.0 - 2.0 * u)

                drawCatenaryLine(in: &context, from: rodTip, to: CGPoint(x: fishX + 2.0 * px, y: fishY + 1.0 * px), sag: 0, color: lineColor)

                let fishSprite = leapingFishFrames[fishWiggleTick]
                let fx = fishX - CGFloat(fishSprite.width) * px * 0.5
                let fy = fishY - CGFloat(fishSprite.height) * px * 0.5
                drawSprite(
                    fishSprite,
                    in: &context,
                    originX: fx,
                    originY: fy,
                    maxWidth: layout.width,
                    flipX: false,
                    isDark: isDark,
                    rotationAngle: tangentPitch,
                    scaleX: CGFloat(1.0 + flightStretch),
                    scaleY: CGFloat(1.0 - flightStretch * 0.7)
                )

                if u < 0.42 {
                    drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: u / 0.42, isDark: isDark)
                } else if u > 0.78 {
                    drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: (u - 0.78) / 0.22, isDark: isDark)
                }
            }
            return
        }

        // Beat 2 (10.30..11.75s): Heavy boot strain -> gravity arc with angular-momentum tumble + splashes + `?`
        if isBeat2 {
            let u = clamp01((localT - 10.30) / 1.38)
            // Brief heavy breakaway drag (`u < 0.16`) before popping free on true gravity parabola
            let liftU = clamp01((u - 0.12) / 0.88)
            let bootX = layout.holeCenterX - CGFloat(sin(liftU * .pi) * 9.0) * px
            let bootY = layout.holeCenterY - 1.0 * px - parabolicArc(liftU, peak: 14.2 * px)
            drawCatenaryLine(in: &context, from: rodTip, to: CGPoint(x: bootX, y: bootY), sag: 0, color: lineColor)

            let bootAngle = -liftU * 3.5 * .pi
            let bx = bootX - CGFloat(oldBootSprite.width) * px * 0.5
            let by = bootY - CGFloat(oldBootSprite.height) * px * 0.5
            drawSprite(oldBootSprite, in: &context, originX: bx, originY: by, maxWidth: layout.width, flipX: false, isDark: isDark, rotationAngle: bootAngle)

            if liftU > 0.01 && liftU < 0.36 {
                drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: liftU / 0.36, isDark: isDark)
            } else if liftU > 0.80 {
                drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: (liftU - 0.80) / 0.20, isDark: isDark)
            }

            if localT >= 10.75 && localT < 11.65 {
                drawEmote(
                    emoteQuestionSprite,
                    in: &context,
                    anchorX: anglerX + 8.0 * px,
                    anchorTopY: anglerY,
                    maxWidth: layout.width,
                    phase: localT - 10.75,
                    isDark: isDark
                )
            }
            return
        }

        // Beat 3 (11.90..12.95s): Short fish tug & rim splash with true velocity-tangent pitch!
        if isBeat3 {
            let u = clamp01((localT - 11.90) / 0.95)
            let peak: CGFloat = 6.8 * px
            let fishX = layout.holeCenterX - CGFloat(sin(u * .pi) * 2.6) * px
            let fishY = layout.holeCenterY - 1.0 * px - parabolicArc(u, peak: peak)
            let dy = -Double(4.0 * peak) * (1.0 - 2.0 * u)
            let tangentPitch = atan2(dy, 18.0 * Double(px)) * 0.65

            drawCatenaryLine(in: &context, from: rodTip, to: CGPoint(x: fishX + 1.0 * px, y: fishY), sag: 0, color: lineColor)

            let fishSprite = leapingFishFrames[fishWiggleTick]
            drawSprite(
                fishSprite,
                in: &context,
                originX: fishX - CGFloat(fishSprite.width) * px * 0.5,
                originY: fishY - CGFloat(fishSprite.height) * px * 0.5,
                maxWidth: layout.width,
                flipX: false,
                isDark: isDark,
                rotationAngle: tangentPitch
            )
            drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: u, isDark: isDark)

            if localT < 12.65 {
                drawEmote(
                    emoteExclaimGold,
                    in: &context,
                    anchorX: anglerX + 8.0 * px,
                    anchorTopY: anglerY,
                    maxWidth: layout.width,
                    phase: localT - 11.90,
                    isDark: isDark
                )
            }
            return
        }

        // Calm Fishing Idle (5.68..8.60s and 12.95..16.60s):
        // True damped buoyancy `exp(-k*t) * cos(w*t)` right after splash + natural slack catenary line!
        let splashElapsed = localT < 8.60 ? (localT - 5.68) : (localT - 12.95)
        let buoyancy = dampedSpring(elapsed: splashElapsed, damping: 2.8, omega: 13.5) * 2.15
        let gentleWave = sin(localT * 3.2) * 0.55
        let bobDip = CGFloat(buoyancy + gentleWave) * px
        let waterPt = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY - 0.5 * px + bobDip)
        let slackSag = CGFloat(2.45 + 0.45 * sin(localT * 3.2 - 0.6) - buoyancy * 0.35) * px

        drawCatenaryLine(in: &context, from: rodTip, to: waterPt, sag: max(0.3 * px, slackSag), color: lineColor)
        drawRedBobber(in: &context, at: waterPt)

        // Crisp water splash droplets immediately when cast bobber hits the hole (5.68..6.04s)
        if localT >= 5.68 && localT < 6.04 {
            drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: (localT - 5.68) / 0.36, isDark: isDark)
        }

        if localT >= 6.40 && localT < 8.10 {
            let dotIdx = Int(floor((localT - 6.40) * 2.2)) % max(1, emoteDotsFrames.count)
            drawEmote(
                emoteDotsFrames[dotIdx],
                in: &context,
                anchorX: anglerX + 8.0 * px,
                anchorTopY: anglerY + 1.0 * px,
                maxWidth: layout.width,
                phase: localT - 6.40,
                isDark: isDark
            )
        }
    }

    private static func drawRedBobber(in context: inout GraphicsContext, at pt: CGPoint) {
        fillFinePixel(in: &context, x: pt.x - 1.0 * px, y: pt.y - 2.0 * px, width: 2.0 * px, height: 1.5 * px, color: Color(hex: 0xBE5E68))
        fillFinePixel(in: &context, x: pt.x - 1.0 * px, y: pt.y - 0.5 * px, width: 2.0 * px, height: 1.0 * px, color: Color(hex: 0xFFFFFF))
    }

    private static func drawAugerSnowSprayRing(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        phase: Double,
        isDark: Bool
    ) {
        let sprayColor = isDark ? Color(hex: 0xDCF4FF) : Color(hex: 0xFFFFFF)
        let ringCount = 8
        for i in 0..<ringCount {
            let cycle = (phase * 2.8 + Double(i) * 0.13).truncatingRemainder(dividingBy: 1.0)
            let angle = (Double(i) / Double(ringCount)) * 2.0 * .pi + phase * 6.0
            let rx = CGFloat(cos(angle)) * (3.5 + CGFloat(cycle) * 8.0) * px
            let ry = (CGFloat(sin(angle)) * (1.2 + CGFloat(cycle) * 2.2) - CGFloat(sin(cycle * .pi) * 3.8)) * px
            let alpha = max(0, (1.0 - cycle) * (isDark ? 0.82 : 0.90))
            fillFinePixel(
                in: &context,
                x: centerX + rx,
                y: baselineY + ry,
                width: 1.4 * animPx,
                height: 1.4 * animPx,
                color: sprayColor.opacity(alpha)
            )
        }
    }

    private static func drawWaterSplashDroplets(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        progress: Double,
        isDark: Bool
    ) {
        let p = clamp01(progress)
        let alpha = max(0, (1.0 - p) * 0.88)
        guard alpha > 0.02 else { return }
        let dropColor = (isDark ? Color(hex: 0x9BDCE6) : Color(hex: 0x73BFD0)).opacity(alpha)
        let whiteTip = Color(hex: 0xFFFFFF).opacity(alpha * 0.85)
        let offsets: [(CGFloat, CGFloat)] = [(-9, -6), (-5, -10), (-1, -11), (3, -10), (7, -8), (10, -5)]
        for (idx, (dx, dy)) in offsets.enumerated() {
            let x = centerX + dx * px * CGFloat(p)
            let y = centerY + dy * px * CGFloat(sin(p * .pi))
            fillFinePixel(in: &context, x: x, y: y, width: 1.4 * animPx, height: 1.4 * animPx, color: idx % 2 == 0 ? dropColor : whiteTip)
        }
    }

    private static func drawSnowDustPuff(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        progress: Double,
        isDark: Bool
    ) {
        let p = clamp01(progress)
        let alpha = max(0, (1.0 - p) * (isDark ? 0.74 : 0.86))
        guard alpha > 0.02 else { return }
        let puffColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity(alpha)
        let dirs: [(CGFloat, CGFloat)] = [(-9, -2), (-5, -5), (0, -6), (5, -5), (9, -2), (-3, -3), (4, -3)]
        for (dx, dy) in dirs {
            let x = centerX + dx * px * CGFloat(easeOutCubic(p))
            let y = baselineY + dy * px * CGFloat(p)
            fillFinePixel(in: &context, x: x, y: y, width: 1.4 * animPx, height: 1.4 * animPx, color: puffColor)
        }
    }

    private static func drawDrillingIceHoleOpening(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        progress: Double,
        localT: Double,
        isDark: Bool
    ) {
        // Smooth easeOutCubic widening while drilling (eliminates 4-step quantized radius jump)
        let scale = CGFloat(0.18 + 0.82 * easeOutCubic(progress))
        let rimColor = (isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)).opacity(0.72)
        let waterColor = (isDark ? Color(hex: 0x071B33) : Color(hex: 0x1E4B73)).opacity(0.84)
        let rw = 20.0 * px * scale
        let rh = 4.6 * px * scale
        fillFinePixel(in: &context, x: centerX - rw * 0.5, y: centerY - rh * 0.5, width: rw, height: rh, color: rimColor)
        fillFinePixel(in: &context, x: centerX - rw * 0.4, y: centerY - rh * 0.35, width: rw * 0.8, height: max(animPx, rh * 0.7), color: waterColor)
    }

    /// 6-Stage Crystalline Ice-Hole Freeze-Over (`0.0s .. 4.0s`, overlapping diegetic pack-up):
    ///   Stage 0 (0.00–0.65s): white frost specks crystallizing around dark navy water rim
    ///   Stage 1 (0.65–1.30s): cross-hatched frost lattice spanning the dark hole
    ///   Stage 2 (1.30–1.95s): dithered checkerboard ice-blue fill closing the dark core
    ///   Stage 3 (1.95–2.60s): pale translucent glacier disk with crisp pixel-white rim
    ///   Stage 4 (2.60–3.25s): solid ice-blue circle + subtle white rim
    ///   Stage 5 (3.25–3.95s): faint ghost ring fading softly to 0 residual pixels at 4.00s!
    private static func drawCrystallineFreezeOverHole(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        freezeElapsed: Double,
        isDark: Bool
    ) {
        guard freezeElapsed >= 0 && freezeElapsed < 3.98 else { return }

        let frostWhite = isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)
        let iceBlue = isDark ? Color(hex: 0x2B5F88) : Color(hex: 0x8FC4EB)
        let paleIce = isDark ? Color(hex: 0x4E8BB8) : Color(hex: 0xAEDEF7)
        let waterOuter = isDark ? Color(hex: 0x0C2844) : Color(hex: 0x26547C)
        let waterCore = isDark ? Color(hex: 0x071A30) : Color(hex: 0x16395B)

        if freezeElapsed < 0.65 {
            // Stage 1: Dark hole + discrete white frost specks encroaching inward from rim
            drawPixelIceHole(in: &context, centerX: centerX, centerY: centerY, alpha: 1.0, localT: freezeElapsed, isDark: isDark)
            let specks: [(CGFloat, CGFloat)] = [(-8, -1.5), (-5, -2.0), (-2, 1.5), (3, -1.5), (6, 1.0), (8, -1.0), (-6, 1.5), (1, -2.0)]
            for (dx, dy) in specks {
                fillFinePixel(in: &context, x: centerX + dx * px, y: centerY + dy * px, width: 1.5 * px, height: 1.0 * px, color: frostWhite.opacity(0.84))
            }
        } else if freezeElapsed < 1.30 {
            // Stage 2: Cross-hatch frost lattice across dark navy water
            fillFinePixel(in: &context, x: centerX - 10.0 * px, y: centerY - 2.0 * px, width: 20.0 * px, height: 4.0 * px, color: frostWhite.opacity(0.74))
            fillFinePixel(in: &context, x: centerX - 8.5 * px, y: centerY - 1.5 * px, width: 17.0 * px, height: 3.0 * px, color: waterOuter.opacity(0.74))
            fillFinePixel(in: &context, x: centerX - 6.0 * px, y: centerY - 1.0 * px, width: 12.0 * px, height: 2.0 * px, color: waterCore.opacity(0.72))
            for i in stride(from: -7, through: 7, by: 3) {
                fillFinePixel(in: &context, x: centerX + CGFloat(i) * px, y: centerY - 1.5 * px, width: 1.0 * px, height: 3.0 * px, color: frostWhite.opacity(0.76))
            }
            fillFinePixel(in: &context, x: centerX - 7.0 * px, y: centerY - 0.5 * px, width: 14.0 * px, height: 1.0 * px, color: paleIce.opacity(0.74))
        } else if freezeElapsed < 1.95 {
            // Stage 3: Dithered checkerboard ice-blue fill closing the hole
            fillFinePixel(in: &context, x: centerX - 10.0 * px, y: centerY - 2.0 * px, width: 20.0 * px, height: 4.0 * px, color: frostWhite.opacity(0.72))
            fillFinePixel(in: &context, x: centerX - 8.5 * px, y: centerY - 1.5 * px, width: 17.0 * px, height: 3.0 * px, color: iceBlue.opacity(0.74))
            for row in -1...1 {
                for col in stride(from: -7, through: 7, by: 2) {
                    let checker = (col + row) % 2 == 0
                    fillFinePixel(
                        in: &context,
                        x: centerX + CGFloat(col) * px,
                        y: centerY + CGFloat(row) * px,
                        width: 1.0 * px,
                        height: 1.0 * px,
                        color: checker ? frostWhite.opacity(0.70) : waterOuter.opacity(0.42)
                    )
                }
            }
        } else if freezeElapsed < 2.60 {
            // Stage 4: Pale translucent ice disk + crisp white rim
            fillFinePixel(in: &context, x: centerX - 10.0 * px, y: centerY - 2.0 * px, width: 20.0 * px, height: 4.0 * px, color: frostWhite.opacity(0.64))
            fillFinePixel(in: &context, x: centerX - 8.5 * px, y: centerY - 1.5 * px, width: 17.0 * px, height: 3.0 * px, color: paleIce.opacity(0.68))
            fillFinePixel(in: &context, x: centerX - 5.0 * px, y: centerY - 0.5 * px, width: 10.0 * px, height: 1.0 * px, color: frostWhite.opacity(0.48))
        } else if freezeElapsed < 3.25 {
            // Stage 5: Solid ice-blue circle + crisp receding white ring
            let ringRect = CGRect(x: centerX - 9.0 * px, y: centerY - 2.0 * px, width: 18.0 * px, height: 4.0 * px)
            context.fill(Path(ellipseIn: ringRect), with: .color(iceBlue.opacity(0.42)))
            context.stroke(Path(ellipseIn: ringRect), with: .color(frostWhite.opacity(0.54)), lineWidth: animPx)
        } else {
            // Stage 6 (3.25..3.95s): Faint ghost ring dissolving to 0 residual pixels
            let fade = max(0.0, 1.0 - (freezeElapsed - 3.25) / 0.70)
            let ringRect = CGRect(x: centerX - 8.5 * px, y: centerY - 1.8 * px, width: 17.0 * px, height: 3.6 * px)
            context.stroke(Path(ellipseIn: ringRect), with: .color(frostWhite.opacity(0.36 * fade)), lineWidth: animPx * 0.85)
        }
    }

    // MARK: Scene 1 — Bilateral 3-Wave Ice Hockey & Diegetic Pack-Out (`hockey`, 24–48s)

    private struct HockeySkaterPose {
        let x: CGFloat
        let y: CGFloat
        let hop: CGFloat
        let hopVy: CGFloat
        let speed: Double
        let stridePhase: Double
        let flipX: Bool
        let active: Bool
        let physics: ActorPhysicsTransform
        let brakeIntensity: Double
        let brakeSprayDir: CGFloat
    }

    private struct HockeyGoalieState {
        let x: CGFloat
        let y: CGFloat
        let goalX: CGFloat
        let goalY: CGFloat
        let speed: Double
        let stridePhase: Double
        let flipGoalieX: Bool
        let pushing: Bool
        let crouching: Bool
        let active: Bool
        let goalActive: Bool
        let goaliePhysics: ActorPhysicsTransform
        let goalTilt: Double
    }

    /// Raw C¹-continuous horizontal coordinate for Left Center (used for analytic velocity & acceleration lean).
    private static func hockeyLeftCenterRawX(at t: Double, width: CGFloat) -> CGFloat {
        let spriteW: CGFloat = 22.0 * px
        let faceOffX = width * 0.44 - spriteW * 0.5
        if t <= 0.0 {
            return -spriteW - 6.0 * px
        } else if t < 2.75 {
            return lerpCG(-spriteW - 6.0 * px, faceOffX, easeOutCubic(t / 2.75))
        } else if t < 4.45 {
            return faceOffX
        } else if t < 6.40 {
            return lerpCG(faceOffX, width * 0.37 - spriteW * 0.5, easeInOutCubic((t - 4.45) / 1.95))
        } else if t < 9.20 {
            return lerpCG(width * 0.37 - spriteW * 0.5, width * 0.31 - spriteW * 0.5, easeInOutCubic((t - 6.40) / 2.80))
        } else if t < 12.65 {
            return lerpCG(width * 0.31 - spriteW * 0.5, width * 0.54 - spriteW * 0.5, easeInOutCubic((t - 9.20) / 3.45))
        } else if t < 16.40 {
            // Smooth recoil glide after slap-shot (C¹ continuous at 12.65s!)
            let norm = clamp01((t - 12.65) / 1.55)
            return lerpCG(width * 0.54 - spriteW * 0.5, width * 0.46 - spriteW * 0.5, easeInOutCubic(norm))
        } else if t < 17.15 {
            return lerpCG(width * 0.46 - spriteW * 0.5, width * 0.42 - spriteW * 0.5, easeInOutCubic((t - 16.40) / 0.75))
        } else {
            return lerpCG(width * 0.42 - spriteW * 0.5, -spriteW - 8.0 * px, easeInCubic((t - 17.15) / 3.45))
        }
    }

    private static func hockeyRightCenterRawX(at t: Double, width: CGFloat) -> CGFloat {
        let spriteW: CGFloat = 22.0 * px
        let faceOffX = width * 0.56 - spriteW * 0.5
        if t <= 0.0 {
            return width + 6.0 * px
        } else if t < 2.75 {
            return lerpCG(width + 6.0 * px, faceOffX, easeOutCubic(t / 2.75))
        } else if t < 4.45 {
            return faceOffX
        } else if t < 7.40 {
            return lerpCG(faceOffX, width * 0.48 - spriteW * 0.5, easeInOutCubic((t - 4.45) / 2.95))
        } else if t < 9.35 {
            return lerpCG(width * 0.48 - spriteW * 0.5, width * 0.39 - spriteW * 0.5, easeInOutCubic((t - 7.40) / 1.95))
        } else if t < 13.45 {
            return lerpCG(width * 0.39 - spriteW * 0.5, width * 0.61 - spriteW * 0.5, easeInOutCubic((t - 9.35) / 4.10))
        } else if t < 17.15 {
            return lerpCG(width * 0.61 - spriteW * 0.5, width * 0.58 - spriteW * 0.5, easeInOutCubic((t - 13.45) / 3.70))
        } else {
            return lerpCG(width * 0.58 - spriteW * 0.5, width + 8.0 * px, easeInCubic((t - 17.15) / 3.45))
        }
    }

    private static func hockeyLeftWingerRawX(at t: Double, width: CGFloat) -> CGFloat {
        let spriteW: CGFloat = 22.0 * px
        let flankX = width * 0.27 - spriteW * 0.5
        if t <= 1.53 {
            return -spriteW - 6.0 * px
        } else if t < 3.75 {
            return lerpCG(-spriteW - 6.0 * px, flankX, easeOutCubic((t - 1.53) / 2.22))
        } else if t < 16.40 {
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let s = sin(weaveU * .pi)
            let weaveEnv = s * s // C¹ zero-derivative envelope at both 3.75s & 16.40s
            let weaveAmp = min(12.0 * px, width * 0.045)
            return flankX + CGFloat(sin((t - 3.75) * 1.45) * weaveEnv) * weaveAmp
        } else {
            return lerpCG(flankX, -spriteW - 8.0 * px, easeInCubic((t - 16.40) / 3.20))
        }
    }

    private static func hockeyRightWingerRawX(at t: Double, width: CGFloat) -> CGFloat {
        let spriteW: CGFloat = 22.0 * px
        let flankX = width * 0.73 - spriteW * 0.5
        if t <= 1.53 {
            return width + 6.0 * px
        } else if t < 3.75 {
            return lerpCG(width + 6.0 * px, flankX, easeOutCubic((t - 1.53) / 2.22))
        } else if t < 16.40 {
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let s = sin(weaveU * .pi)
            let weaveEnv = s * s
            let weaveAmp = min(12.0 * px, width * 0.045)
            return flankX + CGFloat(sin((t - 3.75) * 1.45 + .pi) * weaveEnv) * weaveAmp
        } else {
            return lerpCG(flankX, width + 8.0 * px, easeInCubic((t - 16.40) / 3.20))
        }
    }

    /// Computes authentic skating lean, brake-carve compression, directional snow-shave intensity & stride pump from `(vx, ax)`.
    private static func computeSkaterKinematicsPhysics(
        vx: Double,
        ax: Double,
        stridePhase: Double,
        speed: Double,
        time: Double,
        breathOffset: Double
    ) -> (physics: ActorPhysicsTransform, brakeIntensity: Double, brakeSprayDir: CGFloat) {
        let lean = velocityDerivedLean(vx: vx, ax: ax, velGain: 0.0040, accGain: 0.0022, maxRadians: 0.22)
        // Hockey-stop brake detection: acceleration strongly opposes velocity (`vx * ax < 0`)
        let isBraking = (vx * ax < -60.0) && abs(vx) > 6.0
        let brakeIntensity = isBraking ? clamp01((-vx * ax - 60.0) / 1400.0) : 0.0
        let brakeSprayDir: CGFloat = vx >= 0 ? 1.0 : -1.0
        let strideKneePump = sin(stridePhase * 2.0 * .pi) * 0.026 * min(1.0, speed)
        let brakeSquash = brakeIntensity * 0.075

        let base = ActorPhysicsTransform(
            scaleX: CGFloat(1.0 + brakeSquash + strideKneePump),
            scaleY: CGFloat(1.0 - brakeSquash - strideKneePump),
            tiltAngle: lean
        )
        return (base.composed(with: idleBreathing(time: time, phaseOffset: breathOffset, amplitude: 0.015)), brakeIntensity, brakeSprayDir)
    }

    private static func hockeyLeftCenterPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let baseY = iceBaseY - 2.6 * px

        guard t >= 0.0 && t <= 20.65 else {
            return HockeySkaterPose(x: -spriteW - 6.0 * px, y: baseY, hop: 0, hopVy: 0, speed: 0, stridePhase: 0, flipX: false, active: false, physics: .identity, brakeIntensity: 0, brakeSprayDir: 1)
        }

        let x = hockeyLeftCenterRawX(at: t, width: width)
        let (vx, ax) = sampleKinematics(at: t) { hockeyLeftCenterRawX(at: $0, width: width) }

        var y = baseY
        var hop: CGFloat = 0
        var hopVy: CGFloat = 0
        var speed: Double = 0.05
        var stridePhase: Double = 0
        var flipX = false
        var extraPhysics = ActorPhysicsTransform.identity

        if t < 2.75 {
            let norm = clamp01(t / 2.75)
            let u = easeOutCubic(norm)
            speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            y = baseY - CGFloat(sin(u * .pi) * 3.0) * px
            stridePhase = u * 10.0
        } else if t < 4.45 {
            // Crouched ready face-off stance + subtle anticipation twitch before winning the draw
            let holdEnv = clamp01((t - 2.75) / 0.25) * clamp01((4.45 - t) / 0.15)
            extraPhysics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.045 * holdEnv),
                scaleY: CGFloat(1.0 - 0.045 * holdEnv),
                tiltAngle: 0.085 * holdEnv
            )
            if t >= 4.28 {
                extraPhysics = extraPhysics.composed(with: anticipationCrouch(norm: (t - 4.28) / 0.17, squash: 0.055, leanBack: 0.05, facingRight: true))
            }
        } else if t < 6.40 {
            let norm = clamp01((t - 4.45) / 1.95)
            let u = easeInOutCubic(norm)
            speed = 0.72 * sin(norm * .pi)
            y = baseY + CGFloat(sin(u * .pi) * 1.4) * px
            stridePhase = u * 9.0
            flipX = t < 5.60
            // Crisp pass flick follow-through at 5.35..5.65s
            if t >= 5.35 && t < 5.65 {
                let pNorm = (t - 5.35) / 0.30
                extraPhysics.tiltAngle += (flipX ? -0.10 : 0.10) * sin(pNorm * .pi)
            }
        } else if t < 9.20 {
            let norm = clamp01((t - 6.40) / 2.80)
            let u = easeInOutCubic(norm)
            speed = 0.78 * sin(norm * .pi)
            y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.6) * px
            stridePhase = u * 14.0
        } else if t < 12.65 {
            let norm = clamp01((t - 9.20) / 3.45)
            let u = easeInOutCubic(norm)
            speed = 0.28 + 0.92 * sin(norm * .pi)
            y = baseY + CGFloat(sin(u * 2.0 * .pi) * 1.5) * px
            stridePhase = u * 24.0
            // Rocket slap-shot anticipation wind-up (`12.10..12.65s`): deep back-lean & crouch!
            if t >= 12.10 {
                let wNorm = clamp01((t - 12.10) / 0.55)
                let env = sin(wNorm * .pi * 0.5)
                extraPhysics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.08 * env),
                    scaleY: CGFloat(1.0 - 0.08 * env),
                    tiltAngle: -0.20 * env
                )
            }
        } else if t < 16.40 {
            let norm = clamp01((t - 12.65) / 1.55)
            let u = easeInOutCubic(norm)
            speed = 0.55 * sin(norm * .pi)
            stridePhase = u * 3.2
            // Explosive slap-shot follow-through snap (`12.65..13.15s`) -> physical victory hops (`13.45..15.80s`)!
            if t < 13.20 {
                let dt = t - 12.65
                let snap = dampedSpring(elapsed: dt, damping: 6.5, omega: 14.0)
                let stretch = sin(clamp01(dt / 0.20) * .pi) * 0.06
                extraPhysics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 - stretch),
                    scaleY: CGFloat(1.0 + stretch),
                    tiltAngle: 0.24 * snap
                )
            } else if t >= 13.45 && t < 15.80 {
                let h = physicalDecayedHops(u: (t - 13.45) / (15.80 - 13.45), cycles: 3.0, height: 3.8 * px)
                hop = h.hop
                hopVy = h.vy
                extraPhysics = h.physics
            }
        } else if t < 17.15 {
            let norm = clamp01((t - 16.40) / 0.75)
            let u = easeInOutCubic(norm)
            speed = 0.48 * sin(norm * .pi)
            stridePhase = u * 3.2
            flipX = true
        } else {
            let norm = clamp01((t - 17.15) / 3.45)
            let u = easeInCubic(norm)
            speed = 0.24 + 1.05 * norm * norm
            y = baseY + CGFloat(sin(u * .pi) * 2.4) * px
            stridePhase = u * 12.0
            flipX = true
        }

        let kin = computeSkaterKinematicsPhysics(vx: vx, ax: ax, stridePhase: stridePhase, speed: speed, time: t, breathOffset: 0.0)
        return HockeySkaterPose(
            x: x, y: y, hop: hop, hopVy: hopVy, speed: speed, stridePhase: stridePhase,
            flipX: flipX, active: true,
            physics: kin.physics.composed(with: extraPhysics),
            brakeIntensity: kin.brakeIntensity,
            brakeSprayDir: kin.brakeSprayDir
        )
    }

    private static func hockeyRightCenterPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let baseY = iceBaseY - 1.4 * px

        guard t >= 0.0 && t <= 20.65 else {
            return HockeySkaterPose(x: width + 6.0 * px, y: baseY, hop: 0, hopVy: 0, speed: 0, stridePhase: 0, flipX: true, active: false, physics: .identity, brakeIntensity: 0, brakeSprayDir: -1)
        }

        let x = hockeyRightCenterRawX(at: t, width: width)
        let (vx, ax) = sampleKinematics(at: t) { hockeyRightCenterRawX(at: $0, width: width) }

        var y = baseY
        var speed: Double = 0.05
        var stridePhase: Double = 0
        var flipX = true
        var extraPhysics = ActorPhysicsTransform.identity

        if t < 2.75 {
            let norm = clamp01(t / 2.75)
            let u = easeOutCubic(norm)
            speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            y = baseY + CGFloat(sin(u * .pi) * 2.8) * px
            stridePhase = u * 10.0 + 3.0
        } else if t < 4.45 {
            let holdEnv = clamp01((t - 2.75) / 0.25) * clamp01((4.45 - t) / 0.15)
            extraPhysics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.045 * holdEnv),
                scaleY: CGFloat(1.0 - 0.045 * holdEnv),
                tiltAngle: -0.085 * holdEnv
            )
            if t >= 4.28 {
                extraPhysics = extraPhysics.composed(with: anticipationCrouch(norm: (t - 4.28) / 0.17, squash: 0.055, leanBack: 0.05, facingRight: false))
            }
        } else if t < 7.40 {
            let norm = clamp01((t - 4.45) / 2.95)
            let u = easeInOutCubic(norm)
            speed = 0.25 + 0.72 * sin(norm * .pi)
            y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.8) * px
            stridePhase = u * 14.0 + 2.0
        } else if t < 9.35 {
            let norm = clamp01((t - 7.40) / 1.95)
            let u = easeInOutCubic(norm)
            speed = 0.28 + 0.78 * sin(norm * .pi)
            y = baseY + CGFloat(sin(u * .pi) * 1.4) * px
            stridePhase = u * 12.5
            // Crimson shot wind-up (`8.10..8.50s`) & follow-through whip (`8.50..8.90s`)!
            if t >= 8.10 && t < 8.50 {
                let wNorm = clamp01((t - 8.10) / 0.40)
                let env = sin(wNorm * .pi * 0.5)
                extraPhysics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.075 * env),
                    scaleY: CGFloat(1.0 - 0.075 * env),
                    tiltAngle: 0.17 * env
                )
            } else if t >= 8.50 && t < 8.95 {
                let dt = t - 8.50
                let snap = dampedSpring(elapsed: dt, damping: 7.0, omega: 15.0)
                let stretch = sin(clamp01(dt / 0.18) * .pi) * 0.05
                extraPhysics = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 - stretch),
                    scaleY: CGFloat(1.0 + stretch),
                    tiltAngle: -0.21 * snap
                )
            }
        } else if t < 13.45 {
            let norm = clamp01((t - 9.35) / 4.10)
            let u = easeInOutCubic(norm)
            speed = 0.25 + 0.75 * sin(norm * .pi)
            y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.5) * px
            stridePhase = u * 20.0 + 4.0
            flipX = t >= 12.60
        } else if t < 17.15 {
            let norm = clamp01((t - 13.45) / 3.70)
            let u = easeInOutCubic(norm)
            speed = 0.34 * sin(norm * .pi)
            stridePhase = u * 10.0
            flipX = t < 16.40
        } else {
            let norm = clamp01((t - 17.15) / 3.45)
            let u = easeInCubic(norm)
            speed = 0.24 + 1.05 * norm * norm
            y = baseY - CGFloat(sin(u * .pi) * 2.2) * px
            stridePhase = u * 12.0 + 3.0
            flipX = false
        }

        let kin = computeSkaterKinematicsPhysics(vx: vx, ax: ax, stridePhase: stridePhase, speed: speed, time: t, breathOffset: 1.4)
        return HockeySkaterPose(
            x: x, y: y, hop: 0, hopVy: 0, speed: speed, stridePhase: stridePhase,
            flipX: flipX, active: true,
            physics: kin.physics.composed(with: extraPhysics),
            brakeIntensity: kin.brakeIntensity,
            brakeSprayDir: kin.brakeSprayDir
        )
    }

    private static func hockeyLeftWingerPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let baseY = iceBaseY - 3.6 * px

        guard t >= 1.53 && t <= 19.65 else {
            return HockeySkaterPose(x: -spriteW - 6.0 * px, y: baseY, hop: 0, hopVy: 0, speed: 0, stridePhase: 0, flipX: false, active: false, physics: .identity, brakeIntensity: 0, brakeSprayDir: 1)
        }

        let x = hockeyLeftWingerRawX(at: t, width: width)
        let (vx, ax) = sampleKinematics(at: t) { hockeyLeftWingerRawX(at: $0, width: width) }

        var y = baseY
        var hop: CGFloat = 0
        var hopVy: CGFloat = 0
        var speed: Double = 0.14
        var stridePhase: Double = 0
        var flipX = false
        var extraPhysics = ActorPhysicsTransform.identity

        if t < 3.75 {
            let norm = clamp01((t - 1.53) / 2.22)
            let u = easeOutCubic(norm)
            speed = 1.05 * (1.0 - norm) * (1.0 - norm)
            y = baseY + CGFloat(sin(u * .pi) * 2.0) * px
            stridePhase = u * 8.0
        } else if t < 16.40 {
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let s = sin(weaveU * .pi)
            let weaveVel = abs(cos((t - 3.75) * 1.45)) * s * s
            speed = 0.14 + 0.42 * weaveVel
            stridePhase = (t - 3.75) * 6.0
            if t >= 13.70 && t < 15.70 {
                let h = physicalDecayedHops(u: (t - 13.70) / (15.70 - 13.70), cycles: 3.0, height: 3.2 * px)
                hop = h.hop
                hopVy = h.vy
                extraPhysics = h.physics
            }
        } else {
            let norm = clamp01((t - 16.40) / 3.20)
            let u = easeInCubic(norm)
            speed = 0.24 + 0.98 * norm * norm
            y = baseY - CGFloat(sin(u * .pi) * 1.8) * px
            stridePhase = u * 11.0
            flipX = true
        }

        let kin = computeSkaterKinematicsPhysics(vx: vx, ax: ax, stridePhase: stridePhase, speed: speed, time: t, breathOffset: 2.3)
        return HockeySkaterPose(
            x: x, y: y, hop: hop, hopVy: hopVy, speed: speed, stridePhase: stridePhase,
            flipX: flipX, active: true,
            physics: kin.physics.composed(with: extraPhysics),
            brakeIntensity: kin.brakeIntensity,
            brakeSprayDir: kin.brakeSprayDir
        )
    }

    private static func hockeyRightWingerPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let baseY = iceBaseY - 3.4 * px

        guard t >= 1.53 && t <= 19.65 else {
            return HockeySkaterPose(x: width + 6.0 * px, y: baseY, hop: 0, hopVy: 0, speed: 0, stridePhase: 0, flipX: true, active: false, physics: .identity, brakeIntensity: 0, brakeSprayDir: -1)
        }

        let x = hockeyRightWingerRawX(at: t, width: width)
        let (vx, ax) = sampleKinematics(at: t) { hockeyRightWingerRawX(at: $0, width: width) }

        var y = baseY
        var speed: Double = 0.14
        var stridePhase: Double = 0
        var flipX = true

        if t < 3.75 {
            let norm = clamp01((t - 1.53) / 2.22)
            let u = easeOutCubic(norm)
            speed = 1.05 * (1.0 - norm) * (1.0 - norm)
            y = baseY - CGFloat(sin(u * .pi) * 2.0) * px
            stridePhase = u * 8.0 + 3.0
        } else if t < 16.40 {
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let s = sin(weaveU * .pi)
            let weaveVel = abs(cos((t - 3.75) * 1.45 + .pi)) * s * s
            speed = 0.14 + 0.42 * weaveVel
            stridePhase = (t - 3.75) * 6.0 + 3.0
        } else {
            let norm = clamp01((t - 16.40) / 3.20)
            let u = easeInCubic(norm)
            speed = 0.24 + 0.98 * norm * norm
            y = baseY + CGFloat(sin(u * .pi) * 1.8) * px
            stridePhase = u * 11.0 + 3.0
            flipX = false
        }

        let kin = computeSkaterKinematicsPhysics(vx: vx, ax: ax, stridePhase: stridePhase, speed: speed, time: t, breathOffset: 3.1)
        return HockeySkaterPose(
            x: x, y: y, hop: 0, hopVy: 0, speed: speed, stridePhase: stridePhase,
            flipX: flipX, active: true,
            physics: kin.physics,
            brakeIntensity: kin.brakeIntensity,
            brakeSprayDir: kin.brakeSprayDir
        )
    }

    /// Wave 2 (+0.58s): Goalies physically push red-framed goal cages in from L & R with heavy push lean & effort heave,
    /// plant them with damped settle rock, guard creases with clutch save reflex, and brace-push both nets back off L & R edges!
    private static func computeHockeyGoalieState(
        isLeft: Bool,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat
    ) -> HockeyGoalieState {
        let goalW = CGFloat(hockeyGoalSprite.width) * px
        let goalH = CGFloat(hockeyGoalSprite.height) * px
        let goalieW = CGFloat(hockeyGoalieCrouchIndigoSprite.width) * px
        let goalY = iceBaseY - goalH
        let goalieY = iceBaseY - 1.6 * px

        let parkedGoalX: CGFloat = isLeft
            ? max(8.0, width * 0.06)
            : min(width - goalW - 8.0, width * 0.94 - goalW)
        let crouchX: CGFloat = isLeft
            ? (parkedGoalX + goalW - 5.0 * px)
            : (parkedGoalX - goalieW + 5.0 * px)
        let pushInBehindX: CGFloat = isLeft
            ? (parkedGoalX - 18.0 * px)
            : (parkedGoalX + goalW - 4.0 * px)
        let pushOutGrabX: CGFloat = isLeft
            ? (parkedGoalX + goalW - 4.0 * px)
            : (parkedGoalX - 18.0 * px)
        let offGoalX: CGFloat = isLeft ? (-goalW - 24.0 * px) : (width + 24.0 * px)
        let offGoalieX: CGFloat = isLeft ? (-goalW - goalieW - 18.0 * px) : (width + goalW + 18.0 * px)

        // Net elastic recoil & damped tilt when Left center scores into Right net (13.30..14.30s) + subtle plant settle at 2.35s
        let rattleX: CGFloat
        var goalTilt: Double = 0.0
        if !isLeft && localT >= 13.30 && localT < 14.35 {
            let dt = localT - 13.30
            let recoil = dampedSpring(elapsed: dt, damping: 5.5, omega: 24.0)
            rattleX = CGFloat(recoil * 2.5) * px
            goalTilt = recoil * 0.085
        } else {
            rattleX = 0
            if localT >= 2.35 && localT < 2.85 {
                let settle = dampedSpring(elapsed: localT - 2.35, damping: 10.0, omega: 22.0)
                goalTilt = (isLeft ? 1.0 : -1.0) * settle * 0.036
            }
        }

        if localT < 0.58 || localT > 22.08 {
            return HockeyGoalieState(
                x: offGoalieX, y: goalieY, goalX: offGoalX, goalY: goalY,
                speed: 0, stridePhase: 0, flipGoalieX: !isLeft, pushing: false, crouching: false, active: false, goalActive: false,
                goaliePhysics: .identity, goalTilt: 0
            )
        } else if localT < 2.35 {
            // Wave 2 Push-In: Goalie leans deeply INTO the heavy goal frame with rhythmic push heaves!
            let norm = clamp01((localT - 0.58) / 1.77)
            let u = easeOutCubic(norm)
            let gx = lerpCG(offGoalX, parkedGoalX, u)
            let goalieX = isLeft ? (gx - 18.0 * px) : (gx + goalW - 4.0 * px)
            let pushEffort = max(0.0, 1.0 - norm * 1.08)
            let pushPulse = sin(u * 5.0 * 2.0 * .pi) * sin(norm * .pi)
            let dir: Double = isLeft ? 1.0 : -1.0
            let physics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.048 * pushEffort + 0.028 * pushPulse),
                scaleY: CGFloat(1.0 - 0.048 * pushEffort - 0.028 * pushPulse),
                tiltAngle: dir * (0.19 * pushEffort + 0.038 * pushPulse)
            )
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: gx, goalY: goalY,
                speed: 0.95 * (1.0 - norm) * (1.0 - norm), stridePhase: u * 5.0, flipGoalieX: !isLeft, pushing: true, crouching: false, active: true, goalActive: true,
                goaliePhysics: physics, goalTilt: dir * 0.025 * pushEffort
            )
        } else if localT < 3.25 {
            // Skates smoothly around front of planted net to crease position with turn lean
            let norm = clamp01((localT - 2.35) / 0.90)
            let u = easeInOutCubic(norm)
            let goalieX = lerpCG(pushInBehindX, crouchX, u)
            let arcY = goalieY + CGFloat(sin(u * .pi) * 2.2) * px
            let dir: Double = isLeft ? 1.0 : -1.0
            let physics = ActorPhysicsTransform(
                scaleX: 1.0,
                scaleY: 1.0,
                tiltAngle: dir * 0.11 * sin(norm * .pi)
            ).composed(with: strideSquash(u: norm, stridePhase: u * 4.0))
            return HockeyGoalieState(
                x: goalieX, y: arcY, goalX: parkedGoalX, goalY: goalY,
                speed: 0.65 * sin(norm * .pi), stridePhase: u * 4.0, flipGoalieX: !isLeft, pushing: false, crouching: false, active: true, goalActive: true,
                goaliePhysics: physics, goalTilt: goalTilt
            )
        } else if localT < 17.50 {
            // Crouched alertly in crease with living idle breathing & clutch pad-save squash reflex (`9.08..9.62s`)!
            let shiftEnv = clamp01((localT - 3.25) / 0.35) * clamp01((17.50 - localT) / 0.50)
            let shiftY: CGFloat = CGFloat(sin(localT * 2.6 + (isLeft ? 0 : 1.5)) * 0.45 * shiftEnv) * px
            var physics = idleBreathing(time: localT, phaseOffset: isLeft ? 0.5 : 2.1, amplitude: 0.017)
            physics.tiltAngle = sin(localT * 1.9 + (isLeft ? 0 : 1.8)) * 0.025 * shiftEnv
            if isLeft && localT >= 9.08 && localT < 9.65 {
                let dt = localT - 9.08
                let saveSquash = landingSquash(elapsed: dt, strength: 0.12, damping: 8.5, omega: 20.0)
                let blockLean = dampedSpring(elapsed: dt, damping: 7.5, omega: 16.0) * 0.12
                physics = physics.composed(with: saveSquash)
                physics.tiltAngle += blockLean
            } else if !isLeft && localT >= 13.28 && localT < 13.85 {
                // Right goalie startle/recoil on rocket goal!
                let dt = localT - 13.28
                let recoil = dampedSpring(elapsed: dt, damping: 7.0, omega: 15.0)
                physics = physics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.07 * max(0, recoil)),
                    scaleY: CGFloat(1.0 - 0.07 * max(0, recoil)),
                    tiltAngle: 0.11 * recoil
                ))
            }
            return HockeyGoalieState(
                x: crouchX, y: goalieY + shiftY, goalX: parkedGoalX + rattleX, goalY: goalY,
                speed: 0.05, stridePhase: 0, flipGoalieX: !isLeft, pushing: false, crouching: true, active: true, goalActive: true,
                goaliePhysics: physics, goalTilt: goalTilt
            )
        } else if localT < 18.10 {
            // Turns toward net frame and plants gloves flush on the goal post with brace anticipation
            let norm = clamp01((localT - 17.50) / 0.60)
            let u = easeInOutCubic(norm)
            let goalieX = lerpCG(crouchX, pushOutGrabX, u)
            let dir: Double = isLeft ? -1.0 : 1.0
            let physics = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: dir * 0.09 * sin(norm * .pi))
                .composed(with: idleBreathing(time: localT))
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: parkedGoalX, goalY: goalY,
                speed: 0.45 * sin(norm * .pi), stridePhase: u * 2.5, flipGoalieX: isLeft, pushing: true, crouching: false, active: true, goalActive: true,
                goaliePhysics: physics, goalTilt: 0
            )
        } else {
            // Diegetic Pack-Out: brief static-friction brace crouch -> sustained heavy push off the edge!
            let norm = clamp01((localT - 18.10) / 3.92)
            let breakawayNorm = clamp01((localT - 18.22) / 3.80)
            let u = easeInCubic(breakawayNorm)
            let gx = lerpCG(parkedGoalX, offGoalX, u)
            let goalieX = isLeft ? (gx + goalW - 4.0 * px) : (gx - 18.0 * px)
            let dir: Double = isLeft ? -1.0 : 1.0
            let rampIn = easeOutCubic(clamp01((localT - 18.10) / 0.28))
            let pushPulse = sin(u * 10.0 * 2.0 * .pi) * rampIn
            let brace = localT < 18.36
                ? anticipationCrouch(norm: (localT - 18.10) / 0.26, squash: 0.075, leanBack: 0.0, facingRight: !isLeft)
                : .identity
            let physics = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.045 * rampIn + 0.028 * pushPulse),
                scaleY: CGFloat(1.0 - 0.045 * rampIn - 0.028 * pushPulse),
                tiltAngle: dir * (0.20 * rampIn + 0.036 * pushPulse)
            ).composed(with: brace)
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: gx, goalY: goalY,
                speed: 0.25 + 0.90 * norm * norm, stridePhase: u * 10.0, flipGoalieX: isLeft, pushing: true, crouching: false, active: true, goalActive: true,
                goaliePhysics: physics, goalTilt: dir * 0.025 * rampIn
            )
        }
    }

    private static func drawHockeyScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < activeStoryDuration else { return }

        let w = size.width
        let iceBaseY = size.height - 5.0
        let spriteW = CGFloat(hockeyIndigoFrames[0].width) * px
        let spriteH = CGFloat(hockeyIndigoFrames[0].height) * px

        let leftGoalie = computeHockeyGoalieState(isLeft: true, localT: localT, width: w, iceBaseY: iceBaseY)
        let rightGoalie = computeHockeyGoalieState(isLeft: false, localT: localT, width: w, iceBaseY: iceBaseY)

        let leftCenter = hockeyLeftCenterPose(at: localT, width: w, iceBaseY: iceBaseY)
        let rightCenter = hockeyRightCenterPose(at: localT, width: w, iceBaseY: iceBaseY)
        let leftWinger = hockeyLeftWingerPose(at: localT, width: w, iceBaseY: iceBaseY)
        let rightWinger = hockeyRightWingerPose(at: localT, width: w, iceBaseY: iceBaseY)

        // 1. Persistent Curved White Pixel Skate-Blade Scratch Trails (softly healing during pack-out 17.50..22.10s -> 0 residual at 22.2s!)
        let trailHeal = localT < 17.50 ? 1.0 : max(0.0, 1.0 - (localT - 17.50) / 4.55)
        if trailHeal > 0.02 {
            drawPersistentHockeyBladeTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, healAlpha: trailHeal, isDark: isDark, pose: hockeyLeftCenterPose)
            drawPersistentHockeyBladeTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, healAlpha: trailHeal, isDark: isDark, pose: hockeyRightCenterPose)
            drawPersistentHockeyBladeTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, healAlpha: trailHeal, isDark: isDark, pose: hockeyLeftWingerPose)
            drawPersistentHockeyBladeTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, healAlpha: trailHeal, isDark: isDark, pose: hockeyRightWingerPose)
        }

        // 2. Goalies & Pushed Red-Framed Goal Cages
        let leftPushIdx = coupledStrideIndex(u: 1.0, cycles: leftGoalie.stridePhase, frameCount: hockeyGoaliePushIndigoFrames.count, speed: leftGoalie.speed)
        let rightPushIdx = coupledStrideIndex(u: 1.0, cycles: rightGoalie.stridePhase, frameCount: hockeyGoaliePushCrimsonFrames.count, speed: rightGoalie.speed)
        let leftGoalieSkateIdx = coupledStrideIndex(u: 1.0, cycles: leftGoalie.stridePhase, frameCount: 8, speed: leftGoalie.speed)
        let rightGoalieSkateIdx = coupledStrideIndex(u: 1.0, cycles: rightGoalie.stridePhase, frameCount: 8, speed: rightGoalie.speed)

        drawGoalieAndNet(
            in: &context,
            state: leftGoalie,
            isLeft: true,
            pushSprite: hockeyGoaliePushIndigoFrames[leftPushIdx],
            crouchSprite: hockeyGoalieCrouchIndigoSprite,
            skateSprite: hockeyIndigoFrames[leftGoalieSkateIdx],
            width: w,
            iceBaseY: iceBaseY,
            isDark: isDark
        )
        drawGoalieAndNet(
            in: &context,
            state: rightGoalie,
            isLeft: false,
            pushSprite: hockeyGoaliePushCrimsonFrames[rightPushIdx],
            crouchSprite: hockeyGoalieCrouchCrimsonSprite,
            skateSprite: hockeyCrimsonFrames[rightGoalieSkateIdx],
            width: w,
            iceBaseY: iceBaseY,
            isDark: isDark
        )

        // Tiny crystal plant puff when nets lock into creases at 2.35s
        if localT >= 2.32 && localT < 2.80 {
            let pp = (localT - 2.32) / 0.48
            let goalW = CGFloat(hockeyGoalSprite.width) * px
            drawSnowDustPuff(in: &context, centerX: leftGoalie.goalX + goalW * 0.5, baselineY: iceBaseY - 1.0 * px, progress: pp, isDark: isDark)
            drawSnowDustPuff(in: &context, centerX: rightGoalie.goalX + goalW * 0.5, baselineY: iceBaseY - 1.0 * px, progress: pp, isDark: isDark)
        }

        // 3. Wingers (back plane, velocity-coupled limb cadence)
        if leftWinger.active {
            let wf = (localT >= 13.60 && localT < 15.80)
                ? 10
                : coupledStrideIndex(u: 1.0, cycles: leftWinger.stridePhase, frameCount: 8, speed: leftWinger.speed)
            drawHockeySkater(
                in: &context,
                pose: leftWinger,
                sprite: hockeyIndigoFrames[wf],
                spriteW: spriteW,
                spriteH: spriteH,
                width: w,
                localT: localT,
                isDark: isDark,
                scarfHighlight: isDark ? Color(hex: 0x9BDCE6) : Color(hex: 0x73BFD0),
                scarfShadow: isDark ? Color(hex: 0x5BAAC0) : Color(hex: 0x4796AC),
                scarfTimeOffset: 0.6,
                allowIceSpray: true,
                sprayPhaseOffset: 0.2
            )
        }
        if rightWinger.active {
            let wf = coupledStrideIndex(u: 1.0, cycles: rightWinger.stridePhase, frameCount: 8, speed: rightWinger.speed)
            drawHockeySkater(
                in: &context,
                pose: rightWinger,
                sprite: hockeyCrimsonFrames[wf],
                spriteW: spriteW,
                spriteH: spriteH,
                width: w,
                localT: localT,
                isDark: isDark,
                scarfHighlight: Color(hex: 0xF6E8B1),
                scarfShadow: Color(hex: 0xE0B865),
                scarfTimeOffset: 1.9,
                allowIceSpray: true,
                sprayPhaseOffset: 0.55
            )
        }

        // 4. Puck & Centers (foreground plane)
        func bladePoint(for pose: HockeySkaterPose) -> CGPoint {
            let offsetX = pose.flipX ? (3.5 * px) : (spriteW - 3.5 * px)
            return CGPoint(x: pose.x + offsetX, y: pose.y - 1.5 * px)
        }
        let lcBlade = bladePoint(for: leftCenter)
        let rcBlade = bladePoint(for: rightCenter)
        let lwBlade = bladePoint(for: leftWinger)
        let leftNetFront = CGPoint(x: leftGoalie.goalX + CGFloat(hockeyGoalSprite.width) * px + 2.0 * px, y: iceBaseY - 3.0 * px)
        let rightNetInterior = CGPoint(x: rightGoalie.goalX + 8.5 * px, y: iceBaseY - 3.2 * px)

        var p1Frame = (localT >= 2.75 && localT < 4.45)
            ? 0
            : coupledStrideIndex(u: 1.0, cycles: leftCenter.stridePhase, frameCount: 8, speed: leftCenter.speed)
        var p2Frame = (localT >= 2.75 && localT < 4.45)
            ? 0
            : coupledStrideIndex(u: 1.0, cycles: rightCenter.stridePhase, frameCount: 8, speed: rightCenter.speed)

        let puckPos: CGPoint
        var puckVelX: CGFloat = 0
        var puckInFlight = false
        var puckVisible = true

        if localT < 2.55 {
            // Left center carries puck cleanly onto the ice from the left edge!
            puckPos = lcBlade
        } else if localT < 4.45 {
            // Face-off drop at center ice with low-friction ice slide!
            let centerIce = CGPoint(x: w * 0.50, y: iceBaseY - 1.8 * px)
            let dropU = iceGlideOut(clamp01((localT - 2.55) / 0.32), drag: 2.0)
            puckPos = lerpPoint(lcBlade, centerIce, CGFloat(dropU))
        } else if localT < 5.35 {
            puckPos = lcBlade
        } else if localT < 6.00 {
            // Low-friction ice glide pass to left winger
            let u = iceGlideOut((localT - 5.35) / 0.65, drag: 1.35)
            puckPos = lerpPoint(lcBlade, lwBlade, CGFloat(u))
            puckVelX = lwBlade.x - lcBlade.x
            puckInFlight = true
            if localT < 5.65 { p1Frame = 9 }
        } else if localT < 7.20 {
            let u = iceGlideOut((localT - 6.00) / 1.20, drag: 1.6)
            puckPos = lerpPoint(lwBlade, rcBlade, CGFloat(u))
            puckVelX = rcBlade.x - lwBlade.x
            puckInFlight = u < 0.78
        } else if localT < 8.50 {
            puckPos = rcBlade
            if localT >= 8.10 { p2Frame = 8 } // Crimson wind-up!
        } else if localT < 9.10 {
            // Fast low-friction shot toward Left goalie pad!
            let u = iceGlideOut((localT - 8.50) / 0.60, drag: 0.85)
            puckPos = lerpPoint(rcBlade, leftNetFront, CGFloat(u))
            puckVelX = leftNetFront.x - rcBlade.x
            puckInFlight = true
            if localT < 8.85 { p2Frame = 9 }
        } else if localT < 9.75 {
            // Crisp elastic pad rebound off Left goalie out to Left center!
            let u = iceGlideOut((localT - 9.10) / 0.65, drag: 1.55)
            puckPos = lerpPoint(leftNetFront, lcBlade, CGFloat(u))
            puckVelX = lcBlade.x - leftNetFront.x
            puckInFlight = true
        } else if localT < 12.65 {
            puckPos = lcBlade
            if localT >= 12.10 { p1Frame = 8 } // Rocket slap-shot wind-up!
        } else if localT < 13.30 {
            // Rocket glowing `λ` slap-shot with near-zero ice drag into Right goal!
            let u = iceGlideOut((localT - 12.65) / 0.65, drag: 0.65)
            puckPos = lerpPoint(lcBlade, rightNetInterior, CGFloat(u))
            puckVelX = rightNetInterior.x - lcBlade.x
            puckInFlight = true
            p1Frame = 9
        } else if localT < 17.15 {
            // Crisp elastic mesh bounce inside Right goal crease settling smoothly via damped spring!
            let rebound = dampedSpring(elapsed: localT - 13.30, damping: 6.2, omega: 19.0) * 3.2
            puckPos = CGPoint(x: rightNetInterior.x - CGFloat(rebound) * px, y: rightNetInterior.y)
            if localT >= 13.45 && localT < 16.20 { p1Frame = 10 }
        } else {
            // Right center scoops puck out of net and skates it cleanly off the Right edge!
            puckPos = rcBlade
            puckVisible = rightCenter.active
        }

        // Draw Centers depth-sorted
        let drawLC: (inout GraphicsContext) -> Void = { ctx in
            drawHockeySkater(
                in: &ctx,
                pose: leftCenter,
                sprite: hockeyIndigoFrames[p1Frame],
                spriteW: spriteW,
                spriteH: spriteH,
                width: w,
                localT: localT,
                isDark: isDark,
                scarfHighlight: isDark ? Color(hex: 0x9BDCE6) : Color(hex: 0x73BFD0),
                scarfShadow: isDark ? Color(hex: 0x5BAAC0) : Color(hex: 0x4796AC),
                scarfTimeOffset: 0.0,
                allowIceSpray: leftCenter.speed > 0.4,
                sprayPhaseOffset: 0.0
            )
        }
        let drawRC: (inout GraphicsContext) -> Void = { ctx in
            drawHockeySkater(
                in: &ctx,
                pose: rightCenter,
                sprite: hockeyCrimsonFrames[p2Frame],
                spriteW: spriteW,
                spriteH: spriteH,
                width: w,
                localT: localT,
                isDark: isDark,
                scarfHighlight: Color(hex: 0xF6E8B1),
                scarfShadow: Color(hex: 0xE0B865),
                scarfTimeOffset: 1.3,
                allowIceSpray: rightCenter.speed > 0.4,
                sprayPhaseOffset: 0.38
            )
        }

        if leftCenter.y <= rightCenter.y {
            drawLC(&context)
            drawRC(&context)
        } else {
            drawRC(&context)
            drawLC(&context)
        }

        // Glowing Crystal `λ` Puck + sub-pixel velocity streak
        if puckVisible {
            let puckFrame = Int(floor(localT * 7.0)) % max(1, lambdaPuckFrames.count)
            let puckSprite = lambdaPuckFrames[puckFrame]
            let pw = CGFloat(puckSprite.width) * px
            let ph = CGFloat(puckSprite.height) * px
            if puckInFlight {
                let dir: CGFloat = puckVelX >= 0 ? -1.0 : 1.0
                let streakCount = localT >= 12.60 ? 7 : 5
                for step in 1...streakCount {
                    let tx = puckPos.x + dir * CGFloat(step) * 2.6 * px
                    let ty = puckPos.y - 2.0 * px
                    if tx >= 0 && tx < w {
                        let a = max(0, 0.78 - Double(step) * 0.11)
                        fillFinePixel(in: &context, x: tx, y: ty, width: 2.2 * animPx, height: animPx, color: (isDark ? Color(hex: 0x9BDCE6) : Color(hex: 0x4796AC)).opacity(a))
                    }
                }
            }
            drawContactShadow(in: &context, centerX: puckPos.x, baselineY: puckPos.y + 0.5 * px, radiusX: 4.0 * px, isDark: isDark)
            drawSprite(puckSprite, in: &context, originX: puckPos.x - pw * 0.5, originY: puckPos.y - ph + 1.5 * px, maxWidth: w, flipX: false, isDark: isDark)
        }

        // Story FX: Left goalie clutch save spark (9.08..9.75s) & Slap-Shot Goal Celebration (13.30..16.20s)
        if localT >= 9.08 && localT < 9.75 {
            drawSparkleBurst(in: &context, centerX: leftNetFront.x, centerY: leftNetFront.y - 2.0 * px, progress: (localT - 9.08) / 0.67, radius: 12.0 * px, primary: Color(hex: 0x9BDCE6), secondary: Color(hex: 0xFFFFFF))
            drawEmote(emoteExclaimGold, in: &context, anchorX: leftGoalie.x + 11.0 * px, anchorTopY: leftGoalie.y - spriteH, maxWidth: w, phase: localT - 9.08, isDark: isDark)
        }
        if localT >= 13.30 && localT < 15.10 {
            let gp = (localT - 13.30) / 1.80
            drawSparkleBurst(in: &context, centerX: rightGoalie.goalX + 6.0 * px, centerY: rightGoalie.goalY + 6.0 * px, progress: gp, radius: 18.0 * px, primary: Color(hex: 0xE0B865), secondary: Color(hex: 0x9BDCE6))
        }
        if localT >= 13.50 && localT < 16.20 && leftCenter.active {
            drawEmote(emoteStarSprite, in: &context, anchorX: leftCenter.x + 10.0 * px, anchorTopY: leftCenter.y - spriteH - leftCenter.hop, maxWidth: w, phase: localT - 13.50, isDark: isDark)
        }
        if localT >= 14.30 && localT < 16.20 && leftWinger.active {
            drawEmote(emoteMusicSprite, in: &context, anchorX: leftWinger.x + 10.0 * px, anchorTopY: leftWinger.y - spriteH - leftWinger.hop, maxWidth: w, phase: localT - 14.30, isDark: isDark)
        }
    }

    private static func drawGoalieAndNet(
        in context: inout GraphicsContext,
        state: HockeyGoalieState,
        isLeft: Bool,
        pushSprite: PixelSprite,
        crouchSprite: PixelSprite,
        skateSprite: PixelSprite,
        width: CGFloat,
        iceBaseY: CGFloat,
        isDark: Bool
    ) {
        let goalW = CGFloat(hockeyGoalSprite.width) * px
        let drawNet: (inout GraphicsContext) -> Void = { ctx in
            guard state.goalActive else { return }
            let gx = state.goalX
            drawContactShadow(in: &ctx, centerX: gx + goalW * 0.5, baselineY: iceBaseY, radiusX: goalW * 0.52, isDark: isDark)
            drawIceReflection(hockeyGoalSprite, in: &ctx, originX: gx, baselineY: iceBaseY, hopHeight: 0, maxWidth: width, flipX: isLeft, isDark: isDark, tiltAngle: state.goalTilt)
            drawSprite(hockeyGoalSprite, in: &ctx, originX: gx, originY: state.goalY, maxWidth: width, flipX: isLeft, isDark: isDark, tiltAngle: state.goalTilt)
        }

        let drawGoalie: (inout GraphicsContext) -> Void = { ctx in
            guard state.active else { return }
            let sprite: PixelSprite = state.pushing ? pushSprite : (state.crouching ? crouchSprite : skateSprite)
            drawGroundedActor(sprite, in: &ctx, x: state.x, baselineY: state.y, hop: 0, maxWidth: width, flipX: state.flipGoalieX, isDark: isDark, physics: state.goaliePhysics)
        }

        // When crouched in front of the crease, draw net behind goalie; when pushing from behind, draw goalie behind net.
        if state.crouching {
            drawNet(&context)
            drawGoalie(&context)
        } else {
            drawGoalie(&context)
            drawNet(&context)
        }
    }

    private static func drawHockeySkater(
        in context: inout GraphicsContext,
        pose: HockeySkaterPose,
        sprite: PixelSprite,
        spriteW: CGFloat,
        spriteH: CGFloat,
        width: CGFloat,
        localT: Double,
        isDark: Bool,
        scarfHighlight: Color,
        scarfShadow: Color,
        scarfTimeOffset: Double,
        allowIceSpray: Bool,
        sprayPhaseOffset: Double
    ) {
        guard pose.active else { return }
        let drawX = pose.x
        let drawY = pose.y - spriteH - pose.hop
        let phys = pose.physics
        let shadowScale = max(0.62, 1.0 - Double(pose.hop / px) * 0.08)

        drawContactShadow(in: &context, centerX: drawX + spriteW * 0.45, baselineY: pose.y, radiusX: 8.5 * px * CGFloat(shadowScale) * phys.scaleX, opacityScale: shadowScale, isDark: isDark)
        drawIceReflection(sprite, in: &context, originX: drawX, baselineY: pose.y, hopHeight: pose.hop, maxWidth: width, flipX: pose.flipX, isDark: isDark, scaleX: phys.scaleX, scaleY: phys.scaleY, tiltAngle: phys.tiltAngle)

        let scarfAnchorX = pose.flipX ? (drawX + 14.0 * px) : (drawX + 8.0 * px)
        let leanShiftX = CGFloat(sin(phys.tiltAngle)) * 10.5 * px
        drawFlowingScarfTail(
            in: &context,
            anchorX: scarfAnchorX + leanShiftX,
            anchorY: drawY + 9.5 * px + (1.0 - phys.scaleY) * 10.0 * px,
            trailDir: pose.flipX ? 1.0 : -1.0,
            speed: pose.speed,
            time: localT + scarfTimeOffset,
            highlight: scarfHighlight,
            shadow: scarfShadow,
            segments: 5,
            opacity: 0.92,
            verticalVelocity: pose.hopVy
        )

        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: width, flipX: pose.flipX, isDark: isDark, scaleX: phys.scaleX, scaleY: phys.scaleY, tiltAngle: phys.tiltAngle)

        // Directional hockey-stop snow-shave burst when carving hard against momentum
        if pose.hop < 0.2 * px && pose.brakeIntensity > 0.14 {
            let skateEdgeX = pose.brakeSprayDir > 0 ? (drawX + spriteW - 3.5 * px) : (drawX + 3.5 * px)
            drawBrakeSnowShave(
                in: &context,
                originX: skateEdgeX,
                baselineY: pose.y - 0.8 * px,
                sprayDirX: pose.brakeSprayDir,
                intensity: pose.brakeIntensity,
                phase: localT + sprayPhaseOffset,
                isDark: isDark
            )
        } else if pose.hop < 0.2 * px && pose.speed > 0.38 && allowIceSpray {
            drawIceSpraySparks(
                in: &context,
                originX: pose.flipX ? (drawX + spriteW - 4.0 * px) : (drawX + 4.0 * px),
                baselineY: pose.y - 1.0 * px,
                directionX: pose.flipX ? 1 : -1,
                phase: localT + sprayPhaseOffset,
                isDark: isDark
            )
        }
    }

    /// Persistent curved white pixel skate-blade scratch trails that accumulate across the match
    /// and softly heal into the frozen ice during pack-out (`healAlpha` 1 → 0).
    private static func drawPersistentHockeyBladeTrail(
        in context: inout GraphicsContext,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat,
        healAlpha: Double,
        isDark: Bool,
        pose: (Double, CGFloat, CGFloat) -> HockeySkaterPose
    ) {
        let trailColorBase = isDark ? Color(hex: 0xBEE8FF) : Color(hex: 0xFFFFFF)
        let samples = 44
        for i in 1...samples {
            let dt = Double(i) * 0.055
            let sampleT = localT - dt
            guard sampleT > 0 else { break }
            let pt = pose(sampleT, width, iceBaseY)
            guard pt.active, pt.hop < 0.4 * px, pt.speed > 0.15 else { continue }
            let tx = pt.x + 10.0 * px
            guard tx >= 1.0 && tx < width - 1.0 else { continue }

            let ageFade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = ageFade * healAlpha * (isDark ? 0.36 : 0.58)
            fillFinePixel(in: &context, x: tx, y: pt.y - 1.0 * px, width: 2.0 * animPx, height: animPx, color: trailColorBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx - 1.5 * px, y: pt.y + 0.5 * px, width: 1.5 * animPx, height: animPx, color: trailColorBase.opacity(alpha * 0.70))
        }
    }

    // MARK: Scene 2 — Diegetic Alpine Skiing: Carve Kicker, Grab Spin & Powder Scatter (`skiing`, 48–72s)

    private struct SkierStoryPose {
        let x: CGFloat
        let groundY: CGFloat
        let hopHeight: CGFloat
        let hopVy: CGFloat
        let speed: Double
        let flipX: Bool
        let frame: Int
        let carving: Bool
        let tumbled: Bool
        let active: Bool
        let physics: ActorPhysicsTransform
        let brakeIntensity: Double
    }

    /// Raw C¹-continuous horizontal position for Alpine Skier across carving, hockey-stop brake, tuck, ramp climb, ballistic flight, landing slide & finale carve.
    private static func skierRawX(at t: Double, width: CGFloat) -> CGFloat {
        let margin: CGFloat = 30.0 * px
        let rampX = min(max(width * 0.38, 76.0 * px), width - 114.0 * px)
        let rampLipX = rampX + CGFloat(skiRampSprite.width) * px - 10.0 * px
        let landX = min(width - 50.0 * px, rampLipX + 52.0 * px)
        let tumbleX = landX + 8.0 * px
        let runUpX = max(14.0 * px, rampX - 58.0 * px)
        let brakeStartX = rampX + 2.0 * px
        let brakeEndX = rampX + 12.0 * px
        let rampEntryX = rampX - 4.0 * px

        if t <= 0.0 {
            return -margin
        } else if t < 3.40 {
            // Hermite entrance matching the exact initial hockey-stop brake velocity at t = 3.40s (C¹ continuous!)
            let norm = clamp01(t / 3.40)
            let dx = brakeStartX - (-margin)
            let vEndPerSec = 3.0 * (brakeEndX - brakeStartX) / 1.30
            let vEndNorm = vEndPerSec * 3.40
            let vStartNorm = dx * 1.25
            return hermiteCG(-margin, brakeStartX, v0: vStartNorm, v1: vEndNorm, t: norm)
        } else if t < 4.70 {
            // Hockey-stop ice-friction brake carve piling up the snow kicker
            let norm = clamp01((t - 3.40) / 1.30)
            return lerpCG(brakeStartX, brakeEndX, easeOutCubic(norm))
        } else if t < 6.00 {
            return lerpCG(brakeEndX, runUpX, easeInOutCubic((t - 4.70) / 1.30))
        } else if t < 7.35 {
            // Aerodynamic tuck accelerating cleanly into the exact ramp-climb velocity at t = 7.35s (C¹ continuous!)
            let norm = clamp01((t - 6.00) / 1.35)
            let vRampPerSec = (rampLipX - rampEntryX) / 0.75
            let vEndNorm = vRampPerSec * 1.35
            return hermiteCG(runUpX, rampEntryX, v0: 0, v1: vEndNorm, t: norm)
        } else if t < 8.10 {
            // Constant-momentum climb up the curved snow kicker lip
            let u = clamp01((t - 7.35) / 0.75)
            return lerpCG(rampEntryX, rampLipX, u)
        } else if t < 10.30 {
            // Constant horizontal momentum in mid-air ballistic gravity flight
            let u = clamp01((t - 8.10) / 2.20)
            return lerpCG(rampLipX, landX, u)
        } else if t < 10.95 {
            // Ice-friction landing slide decelerating smoothly to rest at tumbleX
            let u = iceGlideOut((t - 10.30) / 0.65, drag: 2.8)
            return lerpCG(landX, tumbleX, u)
        } else if t < 14.70 {
            return tumbleX
        } else if t < 16.30 {
            return lerpCG(tumbleX, max(12.0 * px, rampX - 30.0 * px), easeInOutCubic((t - 14.70) / 1.60))
        } else {
            return lerpCG(max(12.0 * px, rampX - 30.0 * px), width + margin, easeInCubic((t - 16.30) / 4.60))
        }
    }

    private static func skierStoryPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> SkierStoryPose {
        let margin: CGFloat = 30.0 * px
        let baseY = iceBaseY - 2.0 * px
        guard t >= 0.0 && t <= 20.95 else {
            return SkierStoryPose(x: t < 0 ? -margin : width + margin, groundY: baseY, hopHeight: 0, hopVy: 0, speed: 0, flipX: false, frame: 0, carving: false, tumbled: false, active: false, physics: .identity, brakeIntensity: 0)
        }

        let rampX = min(max(width * 0.38, 76.0 * px), width - 114.0 * px)
        let rampLipX = rampX + CGFloat(skiRampSprite.width) * px - 10.0 * px
        let landX = min(width - 50.0 * px, rampLipX + 52.0 * px)
        let x = skierRawX(at: t, width: width)
        let (vx, ax) = sampleKinematics(at: t) { skierRawX(at: $0, width: width) }

        if t < 3.40 {
            // Enter cleanly from Left edge carving crisp S-turns with curve-coupled carve lean & knee pump
            let norm = clamp01(t / 3.40)
            let u = easeOutCubic(norm)
            let speed = 0.45 + 0.70 * (1.0 - norm * 0.55)
            let gy = baseY + CGFloat(sin(u * 3.0 * .pi) * 2.2) * px
            let frame = coupledStrideIndex(u: u, cycles: 11.5, frameCount: 6, speed: speed)
            let carveLean = cos(u * 3.0 * .pi) * 0.075 * sin(norm * .pi)
            let kinLean = velocityDerivedLean(vx: vx, ax: ax, velGain: 0.0036, accGain: 0.0016, maxRadians: 0.22)
            let kneePump = abs(sin(u * 3.0 * .pi)) * 0.045 * sin(norm * .pi)
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + kneePump),
                scaleY: CGFloat(1.0 - kneePump),
                tiltAngle: kinLean + carveLean
            )
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, hopVy: 0, speed: speed, flipX: false, frame: frame, carving: true, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 4.70 {
            // Diegetic Hockey-Stop Carve: leans BACK against sliding momentum + deep knee squat + forward snow-shave burst!
            let norm = clamp01((t - 3.40) / 1.30)
            let u = easeOutCubic(norm)
            let brakeEnv = sin(norm * .pi)
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.095 * brakeEnv),
                scaleY: CGFloat(1.0 - 0.095 * brakeEnv),
                tiltAngle: -0.23 * brakeEnv
            ).composed(with: idleBreathing(time: t, amplitude: 0.012))
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, hopVy: 0, speed: 0.65 * (1.0 - u), flipX: false, frame: 10, carving: u < 0.78, tumbled: false, active: true, physics: phys, brakeIntensity: brakeEnv * (1.0 - u * 0.4))
        } else if t < 6.00 {
            // Glides smoothly left to take a run-up with velocity-derived carve lean
            let norm = clamp01((t - 4.70) / 1.30)
            let u = easeInOutCubic(norm)
            let speed = 0.25 + 0.75 * sin(norm * .pi)
            let gy = baseY - CGFloat(sin(u * .pi) * 1.4) * px
            let frame = coupledStrideIndex(u: u, cycles: 6.5, frameCount: 6, speed: speed)
            let lean = velocityDerivedLean(vx: vx, ax: ax, velGain: 0.0038, accGain: 0.0018, maxRadians: 0.20)
            let phys = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: lean)
                .composed(with: strideSquash(u: norm, stridePhase: u * 6.5, strength: 0.025))
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, hopVy: 0, speed: speed, flipX: u < 0.88, frame: frame, carving: true, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 7.35 {
            // Aerodynamic speed tuck accelerating hard toward ramp
            let norm = clamp01((t - 6.00) / 1.35)
            let u = easeInOutCubic(norm)
            let speed = 0.45 + 0.85 * sin(norm * .pi * 0.75)
            let tuckFrame = 6 + (Int(floor(u * 8.0)) % 2)
            let tuckEnv = easeOutCubic(norm)
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.065 * tuckEnv),
                scaleY: CGFloat(1.0 - 0.065 * tuckEnv),
                tiltAngle: 0.19 * tuckEnv
            )
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, hopVy: 0, speed: speed, flipX: false, frame: tuckFrame, carving: true, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 8.10 {
            // Climbing smoothly up the curved snow ramp (`lift = 8.5*px * u²`, C¹ smooth entry!) + pre-launch ski compression anticipation!
            let u = clamp01((t - 7.35) / 0.75)
            let lift = CGFloat(u * u * 8.5) * px
            let vyNorm = CGFloat(u * 2.1)
            // Pitch smoothly upward along curved ramp tangent (`+0.19` tuck -> `-0.30` launch lip angle)
            let slopeTilt = lerpCG(0.19, -0.30, easeInOutCubic(u))
            // Pre-jump compression crouch loading energy right before the lip (`u ∈ 0.55..1.0`)
            let loadU = clamp01((u - 0.55) / 0.45)
            let loadSquash = sin(loadU * .pi) * 0.095
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.04 * (1.0 - u) + loadSquash),
                scaleY: CGFloat(1.0 - 0.04 * (1.0 - u) - loadSquash),
                tiltAngle: Double(slopeTilt)
            )
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: lift, hopVy: vyNorm, speed: 1.25, flipX: false, frame: 6, carving: false, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 10.30 {
            // True constant-gravity ballistic flight (`y = y0 + vy0*dt - 0.5*g*dt²`, C¹ continuous with ramp launch!)
            let dt = t - 8.10
            let flightDur = 2.20
            let u = clamp01(dt / flightDur)
            let y0: Double = 8.5
            let vy0: Double = 17.0 / 0.75 // exact vertical launch velocity from `8.5 * u²` over 0.75s
            let g: Double = 2.0 * (y0 + vy0 * flightDur) / (flightDur * flightDur)
            let liftPx = max(0.0, y0 + vy0 * dt - 0.5 * g * dt * dt)
            let vy = vy0 - g * dt
            let vxPx = Double((landX - rampLipX) / px) / flightDur
            // Velocity-tangent flight pitch (`atan2(-vy, vx)` tilts nose-up on ascent, level at apex, nose-down on descent!)
            let flightPitch = min(max(atan2(-vy, max(vxPx, 12.0)) * 0.48, -0.34), 0.30)

            let isGrab = u >= 0.20 && u <= 0.78
            let isSpinFlip = u >= 0.38 && u <= 0.58
            // Smooth 3D foreshortening during the mid-air spin (`0.30..0.66`) + takeoff spring stretch!
            let takeoffStretch = sin(clamp01(u / 0.16) * .pi) * 0.10
            var spinScaleX: Double = 1.0 - takeoffStretch * 0.85
            if u >= 0.30 && u <= 0.66 {
                let sp = (u - 0.30) / 0.36
                let cosSpin = abs(cos(sp * .pi))
                spinScaleX = max(0.28, cosSpin)
            }
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(spinScaleX),
                scaleY: CGFloat(1.0 + takeoffStretch),
                tiltAngle: flightPitch
            )
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: CGFloat(liftPx) * px, hopVy: CGFloat(vy * 0.12), speed: 1.35, flipX: isSpinFlip, frame: isGrab ? 9 : 8, carving: false, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 10.95 {
            // Heavy landing impact compression (`scaleX: 1.15, scaleY: 0.85`) rolling into comic snow tumble!
            let dt = t - 10.30
            let u = clamp01(dt / 0.65)
            let isSquash = u < 0.30
            let impact = landingSquash(elapsed: dt, strength: 0.15, damping: 8.5, omega: 20.0)
            let pitchForward = sin(clamp01(dt / 0.28) * .pi) * 0.22
            let phys = impact.composed(with: ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: pitchForward))
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, hopVy: 0, speed: isSquash ? 0.55 : 0.08, flipX: false, frame: isSquash ? 10 : 11, carving: false, tumbled: !isSquash, active: true, physics: phys, brakeIntensity: isSquash ? (1.0 - u / 0.30) : 0)
        } else if t < 12.50 {
            // Comic dizzy pause with weary breathing & soft dazed sway
            let dt = t - 10.95
            let swayEnv = sin(clamp01(dt / 1.55) * .pi)
            var phys = idleBreathing(time: t, amplitude: 0.022)
            phys.tiltAngle = sin(dt * 3.4) * 0.045 * swayEnv
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, hopVy: 0, speed: 0.04, flipX: false, frame: 11, carving: false, tumbled: true, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 13.60 {
            // Energetic snow shake-off with damped torso whip & squash/stretch!
            let norm = clamp01((t - 12.50) / 1.10)
            let env = sin(norm * .pi)
            let osc = sin((t - 12.50) * 28.0)
            let shake = CGFloat(env * osc * 1.1) * px
            let phys = ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.06 * abs(osc) * env),
                scaleY: CGFloat(1.0 - 0.05 * abs(osc) * env),
                tiltAngle: osc * 0.12 * env
            )
            return SkierStoryPose(x: x + shake, groundY: baseY, hopHeight: 0, hopVy: 0, speed: 0.28, flipX: false, frame: 12, carving: false, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 14.70 {
            // Recovery spring hop: deep anticipation crouch -> vertical stretch arc -> damped spring landing squash!
            let u = clamp01((t - 13.60) / 1.10)
            let springHop: CGFloat
            let hopVy: CGFloat
            let frame: Int
            let phys: ActorPhysicsTransform
            if u < 0.18 {
                springHop = 0
                hopVy = 0
                frame = 10
                phys = anticipationCrouch(norm: u / 0.18, squash: 0.105, leanBack: 0.08, facingRight: true)
            } else if u < 0.64 {
                let hu = (u - 0.18) / 0.46
                springHop = parabolicArc(hu, peak: 6.2 * px)
                let vyNorm = 1.0 - 2.0 * hu
                hopVy = CGFloat(vyNorm * 2.4)
                frame = 8
                let stretch = 0.095 * abs(vyNorm) * sin(hu * .pi)
                phys = ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 - stretch),
                    scaleY: CGFloat(1.0 + stretch),
                    tiltAngle: -vyNorm * 0.08
                )
            } else {
                springHop = 0
                hopVy = 0
                frame = 0
                let landElapsed = (u - 0.64) * 1.10
                phys = landingSquash(elapsed: landElapsed, strength: 0.125, damping: 9.0, omega: 22.0)
                    .composed(with: idleBreathing(time: t))
            }
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: springHop, hopVy: hopVy, speed: 0.35, flipX: false, frame: frame, carving: false, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else if t < 16.30 {
            // Glides left behind kicker to sweep it clear on the finale run!
            let norm = clamp01((t - 14.70) / 1.60)
            let u = easeInOutCubic(norm)
            let speed = 0.26 + 0.78 * sin(norm * .pi)
            let gy = baseY + CGFloat(sin(u * .pi) * 2.0) * px
            let frame = coupledStrideIndex(u: u, cycles: 8.0, frameCount: 6, speed: speed)
            let lean = velocityDerivedLean(vx: vx, ax: ax, velGain: 0.0038, accGain: 0.0018, maxRadians: 0.21)
            let phys = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: lean)
                .composed(with: strideSquash(u: norm, stridePhase: u * 8.0, strength: 0.026))
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, hopVy: 0, speed: speed, flipX: u < 0.88, frame: frame, carving: true, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        } else {
            // Celebratory finale carve sweeping through & scattering snow kicker into powder, leaning into every S-turn!
            let norm = clamp01((t - 16.30) / 4.60)
            let u = easeInCubic(norm)
            let speed = 0.30 + 1.10 * norm * norm
            let gy = baseY + CGFloat(sin(u * 3.5 * .pi) * 2.2) * px
            let isWaving = t >= 17.80 && t <= 19.70
            let frame = isWaving ? 13 : coupledStrideIndex(u: u, cycles: 16.0, frameCount: 6, speed: speed)
            let kinLean = velocityDerivedLean(vx: vx, ax: ax, velGain: 0.0034, accGain: 0.0016, maxRadians: 0.22)
            let carveRoll = cos(u * 3.5 * .pi) * 0.065 * sin(norm * .pi)
            var phys = ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: kinLean + carveRoll)
                .composed(with: strideSquash(u: norm, stridePhase: u * 16.0, strength: 0.025))
            // Subtle impact compression when carving straight through the snow kicker mound (`17.20..17.65s`)
            if t >= 17.20 && t < 17.75 {
                phys = phys.composed(with: landingSquash(elapsed: t - 17.20, strength: 0.09, damping: 10.0, omega: 20.0))
            }
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, hopVy: 0, speed: speed, flipX: false, frame: frame, carving: true, tumbled: false, active: true, physics: phys, brakeIntensity: 0)
        }
    }

    /// 100% Diegetic Snow Kicker Ramp: piled up in 3 stepped stages by the skier's carve (3.55..4.60s)
    /// and scattered back into flying snow powder in 3 stepped stages on the finale carve (17.20..18.25s)!
    private static func drawDiegeticSnowKicker(
        in context: inout GraphicsContext,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat,
        rampX: CGFloat,
        isDark: Bool
    ) {
        guard localT >= 3.55 && localT < 18.25 else { return }

        let rampW = CGFloat(skiRampSprite.width) * px
        let rampH = CGFloat(skiRampSprite.height) * px
        let rampY = iceBaseY - rampH
        let snowHi = isDark ? Color(hex: 0xE8F2FB) : Color(hex: 0xFFFFFF)
        let snowMid = isDark ? Color(hex: 0xB8D4EA) : Color(hex: 0xCFE4F5)

        if localT < 4.10 {
            // Build Stage 1: Low carved snow mound
            drawContactShadow(in: &context, centerX: rampX + rampW * 0.5, baselineY: iceBaseY, radiusX: 8.5 * px, isDark: isDark)
            fillFinePixel(in: &context, x: rampX + 4.0 * px, y: iceBaseY - 4.0 * px, width: 16.0 * px, height: 4.0 * px, color: snowMid)
            fillFinePixel(in: &context, x: rampX + 8.0 * px, y: iceBaseY - 6.0 * px, width: 10.0 * px, height: 2.0 * px, color: snowHi)
            drawSnowDustPuff(in: &context, centerX: rampX + 12.0 * px, baselineY: iceBaseY - 3.0 * px, progress: (localT - 3.55) / 0.55, isDark: isDark)
        } else if localT < 4.55 {
            // Build Stage 2: Rising kicker crest
            drawContactShadow(in: &context, centerX: rampX + rampW * 0.5, baselineY: iceBaseY, radiusX: 11.0 * px, isDark: isDark)
            fillFinePixel(in: &context, x: rampX + 2.0 * px, y: iceBaseY - 5.0 * px, width: 20.0 * px, height: 5.0 * px, color: snowMid)
            fillFinePixel(in: &context, x: rampX + 7.0 * px, y: iceBaseY - 8.5 * px, width: 14.0 * px, height: 3.5 * px, color: snowHi)
            drawSnowDustPuff(in: &context, centerX: rampX + 14.0 * px, baselineY: iceBaseY - 5.0 * px, progress: (localT - 4.10) / 0.45, isDark: isDark)
        } else if localT < 17.20 {
            // Full Sculpted Snow Kicker Sprite!
            drawContactShadow(in: &context, centerX: rampX + rampW * 0.5, baselineY: iceBaseY, radiusX: 12.0 * px, isDark: isDark)
            drawIceReflection(skiRampSprite, in: &context, originX: rampX, baselineY: iceBaseY, hopHeight: 0, maxWidth: width, flipX: false, isDark: isDark)
            drawSprite(skiRampSprite, in: &context, originX: rampX, originY: rampY, maxWidth: width, flipX: false, isDark: isDark)
        } else if localT < 17.75 {
            // Scatter Stage 1: Skier carves through kicker -> half mound + big snow spray!
            drawContactShadow(in: &context, centerX: rampX + rampW * 0.5, baselineY: iceBaseY, radiusX: 9.0 * px, isDark: isDark)
            fillFinePixel(in: &context, x: rampX + 3.0 * px, y: iceBaseY - 4.5 * px, width: 17.0 * px, height: 4.5 * px, color: snowMid)
            fillFinePixel(in: &context, x: rampX + 8.0 * px, y: iceBaseY - 6.5 * px, width: 10.0 * px, height: 2.0 * px, color: snowHi)
            drawSparkleBurst(in: &context, centerX: rampX + 14.0 * px, centerY: iceBaseY - 6.0 * px, progress: (localT - 17.20) / 0.55, radius: 16.0 * px, primary: snowHi, secondary: snowMid)
        } else {
            // Scatter Stage 2: Low scattered drift dispersing cleanly to flat ice at 18.25s
            let p = (localT - 17.75) / 0.50
            let fade = max(0.0, 1.0 - p)
            fillFinePixel(in: &context, x: rampX + 6.0 * px, y: iceBaseY - 2.0 * px, width: 12.0 * px, height: 2.0 * px, color: snowHi.opacity(0.65 * fade))
            drawSnowDustPuff(in: &context, centerX: rampX + 14.0 * px, baselineY: iceBaseY - 2.0 * px, progress: p, isDark: isDark)
        }
    }

    private static func drawSkiingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < activeStoryDuration else { return }

        let w = size.width
        let iceBaseY = size.height - 5.0
        let rampX = min(max(w * 0.38, 76.0 * px), w - 114.0 * px)

        // 1. Twin Carved Ski Tracks (softly healing during exit 18.0..22.15s -> 0 residual at 22.2s)
        let trackHeal = localT < 18.00 ? 1.0 : max(0.0, 1.0 - (localT - 18.00) / 4.10)
        if trackHeal > 0.02 {
            let trackBase = isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)
            let samples = 38
            for i in 1...samples {
                let sampleT = localT - Double(i) * 0.045
                guard sampleT > 0 else { break }
                let past = skierStoryPose(at: sampleT, width: w, iceBaseY: iceBaseY)
                guard past.active, past.carving, past.hopHeight < 0.6 * px else { continue }
                let tx = past.x + 11.0 * px
                guard tx >= 1.0 && tx < w - 1.0 else { continue }
                let fade = (1.0 - Double(i) / Double(samples + 1)) * trackHeal
                let alpha = fade * (isDark ? 0.40 : 0.62)
                fillFinePixel(in: &context, x: tx, y: past.groundY - 1.5 * px, width: 2.2 * animPx, height: animPx, color: trackBase.opacity(alpha))
                fillFinePixel(in: &context, x: tx, y: past.groundY + 0.5 * px, width: 2.2 * animPx, height: animPx, color: trackBase.opacity(alpha * 0.76))
            }
        }

        // 2. 100% Diegetic Snow Kicker Ramp
        drawDiegeticSnowKicker(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, rampX: rampX, isDark: isDark)

        // 3. Skier Actor, Grounding, Powder Spray & Emotes
        let pose = skierStoryPose(at: localT, width: w, iceBaseY: iceBaseY)
        guard pose.active else { return }

        let sprite = skierFrames[pose.frame]
        let spriteW = CGFloat(sprite.width) * px
        let spriteH = CGFloat(sprite.height) * px
        let drawX = pose.x
        let drawY = pose.groundY - spriteH - pose.hopHeight
        let phys = pose.physics

        let shadowScale = max(0.48, 1.0 - Double(pose.hopHeight / px) * 0.042)
        drawContactShadow(in: &context, centerX: drawX + spriteW * 0.5, baselineY: pose.groundY, radiusX: 10.5 * px * CGFloat(shadowScale) * max(0.75, phys.scaleX), opacityScale: shadowScale, isDark: isDark)
        drawIceReflection(sprite, in: &context, originX: drawX, baselineY: pose.groundY, hopHeight: pose.hopHeight, maxWidth: w, flipX: pose.flipX, isDark: isDark, scaleX: phys.scaleX, scaleY: phys.scaleY, tiltAngle: phys.tiltAngle)

        // Directional brake snow-shave burst during hockey-stop snow-kicker carve & landing skid
        if pose.brakeIntensity > 0.10 && pose.hopHeight < 0.4 * px {
            drawBrakeSnowShave(
                in: &context,
                originX: drawX + spriteW - 4.0 * px,
                baselineY: pose.groundY - 1.0 * px,
                sprayDirX: 1.0,
                intensity: pose.brakeIntensity,
                phase: localT,
                isDark: isDark
            )
        }

        // Dynamic powder carve rooster-tail
        if pose.carving && pose.hopHeight < 0.5 * px {
            let isFinale = localT >= 16.30
            let powderBase = isDark ? Color(hex: 0xE6F7FF) : Color(hex: 0xFFFFFF)
            let tick = localT * (isFinale ? 22.0 : 18.0)
            let count = isFinale ? 10 : 7
            let dir: CGFloat = pose.flipX ? 1.0 : -1.0
            for p in 0..<count {
                let phase = (tick + Double(p) * 0.85).truncatingRemainder(dividingBy: 5.0)
                let norm = phase / 5.0
                let dist = (CGFloat(phase) * (isFinale ? 3.4 : 2.6) + 2.0) * px
                let lift = (CGFloat(sin(norm * .pi)) * (isFinale ? 6.5 : 4.4) + CGFloat(p % 2) * 1.0) * px
                let sx = (pose.flipX ? drawX + spriteW - 3.0 * px : drawX + 3.0 * px) + dir * dist
                let sy = pose.groundY - 1.5 * px - lift
                if sx >= 0 && sx < w {
                    let alpha = max(0, (1.0 - norm) * (isDark ? 0.80 : 0.88))
                    let sz: CGFloat = ((p % 2 == 0) ? 1.4 : 1.0) * animPx
                    fillFinePixel(in: &context, x: sx, y: sy, width: sz, height: sz, color: powderBase.opacity(alpha))
                }
            }
        }

        // Mid-air grab glint, tumble burst & shake-off flecks
        if localT >= 8.50 && localT < 9.60 {
            drawSparkleBurst(in: &context, centerX: drawX + spriteW * 0.5, centerY: drawY + spriteH * 0.5, progress: (localT - 8.50) / 1.10, radius: 13.5 * px, primary: Color(hex: 0xE0B865), secondary: Color(hex: 0xFFFFFF))
        }
        if localT >= 10.30 && localT < 11.40 {
            drawSparkleBurst(in: &context, centerX: drawX + spriteW * 0.45, centerY: pose.groundY - 3.0 * px, progress: (localT - 10.30) / 1.10, radius: 16.5 * px, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8D4EA))
        }
        if localT >= 12.50 && localT < 13.60 {
            let sp = (localT - 12.50).truncatingRemainder(dividingBy: 0.42) / 0.42
            drawSparkleBurst(in: &context, centerX: drawX + spriteW * 0.5, centerY: drawY + spriteH * 0.5, progress: sp, radius: 12.0 * px, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8D4EA))
        }

        if !pose.tumbled {
            let scarfX = pose.flipX ? (drawX + 14.5 * px) : (drawX + 9.5 * px)
            let scarfY = drawY + ((pose.frame == 6 || pose.frame == 7 || pose.frame == 10) ? 10.5 : 8.5) * px
            let leanShiftX = CGFloat(sin(phys.tiltAngle)) * 11.0 * px
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfX + leanShiftX,
                anchorY: scarfY + (1.0 - phys.scaleY) * 10.0 * px,
                trailDir: pose.flipX ? 1.0 : -1.0,
                speed: pose.speed,
                time: localT,
                highlight: Color(hex: 0xDF898F),
                shadow: Color(hex: 0xE0B865),
                segments: 5,
                opacity: 0.92,
                verticalVelocity: pose.hopVy
            )
        }
        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: pose.flipX, isDark: isDark, scaleX: phys.scaleX, scaleY: phys.scaleY, tiltAngle: phys.tiltAngle)

        // Emotes: dizzy `?` + orbiting stars, recovery `!`, finale wave `♪`
        if localT >= 10.95 && localT < 12.50 {
            let dt = localT - 10.95
            drawEmote(emoteQuestionSprite, in: &context, anchorX: drawX + 8.5 * px, anchorTopY: drawY + 8.5 * px, maxWidth: w, phase: dt, isDark: isDark)
            for s in 0..<2 {
                let ang = dt * 5.8 + Double(s) * .pi
                let ox = drawX + 8.5 * px + CGFloat(cos(ang)) * 8.5 * px
                let oy = max(2.0, drawY + 7.0 * px + CGFloat(sin(ang)) * 2.2 * px)
                fillFinePixel(in: &context, x: ox, y: oy, width: 1.8 * animPx, height: 1.8 * animPx, color: Color(hex: 0xE0B865))
                fillFinePixel(in: &context, x: ox + 0.45 * animPx, y: oy + 0.45 * animPx, width: 0.9 * animPx, height: 0.9 * animPx, color: Color(hex: 0xFFFFFF))
            }
        }
        if localT >= 13.85 && localT < 14.80 {
            drawEmote(emoteExclaimGold, in: &context, anchorX: drawX + spriteW * 0.5, anchorTopY: drawY, maxWidth: w, phase: localT - 13.85, isDark: isDark)
        }
        if localT >= 17.80 && localT < 19.90 {
            drawEmote(emoteMusicSprite, in: &context, anchorX: drawX + spriteW * 0.58, anchorTopY: drawY, maxWidth: w, phase: localT - 17.80, isDark: isDark)
        }
    }

    // MARK: Scene 3 — Diegetic Snowman & Living Companion Exit (`snowman`, 72–96s)

    private struct SnowmanSceneLayout {
        let width: CGFloat
        let iceBaseY: CGFloat
        let margin: CGFloat
        let snowmanCenterX: CGFloat
        let snowmanOriginX: CGFloat
        let snowmanOriginY: CGFloat
        let travH: CGFloat
        let buildStandX: CGFloat
    }

    private static func drawSnowmanScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < activeStoryDuration else { return }

        let w = size.width
        let iceBaseY = size.height - 5.0
        let margin: CGFloat = 30.0 * px
        let snowmanCenterX = min(max(w * 0.58, 110.0 * px), w - 46.0 * px)
        let snowmanW = CGFloat(snowmanStage1Base.width) * px
        let snowmanH = CGFloat(snowmanStage1Base.height) * px
        let snowmanOriginX = snowmanCenterX - snowmanW * 0.5
        let layout = SnowmanSceneLayout(
            width: w,
            iceBaseY: iceBaseY,
            margin: margin,
            snowmanCenterX: snowmanCenterX,
            snowmanOriginX: snowmanOriginX,
            snowmanOriginY: iceBaseY - snowmanH,
            travH: CGFloat(travelerWalkFrames[0].height) * px,
            buildStandX: snowmanOriginX - 18.0 * px
        )

        // 1. Rolled Snowball Track (softly heals during exit 16.80..22.15s -> 0 residual at 22.2s)
        let pathHeal = localT < 16.80 ? 1.0 : max(0.0, 1.0 - (localT - 16.80) / 5.30)
        if pathHeal > 0.02 {
            let maxPathX: CGFloat = localT < 4.80
                ? lerpCG(-layout.margin, layout.snowmanCenterX, easeOutCubic(localT / 4.80))
                : layout.snowmanCenterX
            if maxPathX > 4.0 {
                let pathColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity((isDark ? 0.22 : 0.44) * pathHeal)
                var rx: CGFloat = 2.0
                var idx = 0
                let endX = min(w - 4.0, maxPathX)
                while rx < endX {
                    let rowJitter: CGFloat = ((idx % 3 == 0) ? -1.0 : ((idx % 3 == 1) ? 0.5 : 0.0)) * px
                    fillFinePixel(in: &context, x: rx, y: iceBaseY - 0.5 * px + rowJitter, width: 3.0 * animPx, height: 1.4 * animPx, color: pathColor)
                    rx += 5.0 * px
                    idx += 1
                }
            }
        }

        // 2. Living Snowman (built in place with tier-landing squash 4.80..11.80s, awakens 11.80..16.70s, then HOPS OFF RIGHT EDGE WITH TRAVELER 16.70..21.85s!)
        if localT >= 4.80 && localT < 21.85 {
            let sSprite: PixelSprite
            var smOriginX = layout.snowmanOriginX
            var smBounceY: CGFloat = 0
            var smHopVy: CGFloat = 0
            var smAlive = false
            var smScarfSpeed = 0.45
            var smPhysics = ActorPhysicsTransform.identity

            if localT < 7.40 {
                sSprite = snowmanStage1Base
                if localT < 5.35 {
                    smPhysics = landingSquash(elapsed: localT - 4.80, strength: 0.11, damping: 9.5, omega: 20.0)
                }
            } else if localT < 9.40 {
                sSprite = snowmanStage2Torso
                if localT < 7.95 {
                    smPhysics = landingSquash(elapsed: localT - 7.40, strength: 0.125, damping: 9.0, omega: 21.0)
                }
            } else if localT < 10.65 {
                sSprite = snowmanStage3Bare
                if localT < 9.95 {
                    smPhysics = landingSquash(elapsed: localT - 9.40, strength: 0.12, damping: 9.0, omega: 21.0)
                }
            } else if localT < 11.80 {
                sSprite = snowmanStage4HatCarrot
                if localT < 11.20 {
                    smPhysics = landingSquash(elapsed: localT - 10.65, strength: 0.085, damping: 10.0, omega: 22.0)
                }
            } else if localT < 15.20 {
                smAlive = true
                let mt = localT - 11.80
                let seq = [1, 0, 2, 3, 4, 1, 2, 3, 0, 4]
                let idx = seq[Int(floor(mt * 4.5)) % seq.count]
                sSprite = snowmanAliveFrames[idx]
                // Springy magic awakening pop-stretch at 11.80s + joyful living dance sway & bounce squash!
                let wakePop = dampedSpring(elapsed: mt, damping: 6.5, omega: 18.0) * 0.11
                let danceEnv = clamp01(mt / 0.25) * clamp01((15.20 - localT) / 0.30)
                let hopSample = physicalHopCycle(phase: mt / 0.68, peakHeight: 2.5 * px * CGFloat(danceEnv), squashStrength: 0.085 * danceEnv, leanForward: 0.0)
                smBounceY = hopSample.hop
                smHopVy = hopSample.vy
                smPhysics = hopSample.physics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 - wakePop * 0.8),
                    scaleY: CGFloat(1.0 + wakePop),
                    tiltAngle: sin(mt * 5.2) * 0.085 * danceEnv
                ))
            } else if localT < 16.70 {
                smAlive = true
                let waveTick = Int(floor((localT - 15.20) * 4.0)) % 2
                sSprite = snowmanAliveFrames[waveTick == 0 ? 5 : 0]
                let wt = localT - 15.20
                let waveEnv = sin(clamp01(wt / 1.50) * .pi)
                smPhysics = idleBreathing(time: localT, phaseOffset: 0.9, amplitude: 0.018)
                smPhysics.tiltAngle = sin(wt * 4.2) * 0.055 * waveEnv
            } else {
                // Diegetic Companion Exit: Living Snowman hops merrily right off the edge with full anticipation -> gravity stretch -> landing squash!
                smAlive = true
                let norm = clamp01((localT - 16.70) / 5.05)
                let u = easeInCubic(norm)
                smOriginX = lerpCG(layout.snowmanOriginX, w + layout.margin, u)
                let hopSample = physicalHopCycle(
                    phase: (localT - 16.70) / 0.62,
                    peakHeight: 3.6 * px,
                    squashStrength: 0.11,
                    leanForward: 0.11 + 0.06 * u
                )
                smBounceY = hopSample.hop
                smHopVy = hopSample.vy
                smPhysics = hopSample.physics
                let hopIdx = smBounceY > 1.2 * px ? 2 : 0
                sSprite = snowmanAliveFrames[hopIdx]
                smScarfSpeed = 0.55 + 0.85 * u
            }

            let shadowScale = max(0.65, 1.0 - Double(smBounceY / px) * 0.08)
            drawContactShadow(in: &context, centerX: smOriginX + snowmanW * 0.5, baselineY: iceBaseY, radiusX: 8.5 * px * CGFloat(shadowScale) * smPhysics.scaleX, opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sSprite, in: &context, originX: smOriginX, baselineY: iceBaseY, hopHeight: smBounceY, maxWidth: w, flipX: false, isDark: isDark, scaleX: smPhysics.scaleX, scaleY: smPhysics.scaleY, tiltAngle: smPhysics.tiltAngle)
            if smAlive {
                let leanShiftX = CGFloat(sin(smPhysics.tiltAngle)) * 10.0 * px
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: smOriginX + (localT >= 16.70 ? 6.0 : 12.5) * px + leanShiftX,
                    anchorY: layout.snowmanOriginY - smBounceY + 10.0 * px + (1.0 - smPhysics.scaleY) * 10.0 * px,
                    trailDir: localT >= 16.70 ? -1.0 : 1.0,
                    speed: smScarfSpeed,
                    time: localT,
                    highlight: Color(hex: 0xDF898F),
                    shadow: Color(hex: 0xBE5E68),
                    segments: 4,
                    opacity: 0.92,
                    verticalVelocity: smHopVy
                )
            }
            drawSprite(sSprite, in: &context, originX: smOriginX, originY: layout.snowmanOriginY - smBounceY, maxWidth: w, flipX: false, isDark: isDark, scaleX: smPhysics.scaleX, scaleY: smPhysics.scaleY, tiltAngle: smPhysics.tiltAngle)
        }

        // 3. Traveler Building & Departing Alongside Living Snowman (heavy push lean, anticipation toss, rolling snowball physics & living breath)
        var travX: CGFloat = layout.buildStandX
        var travHop: CGFloat = 0
        var travHopVy: CGFloat = 0
        var travSpeed: Double = 0.2
        var travFlipX = false
        var travSprite: PixelSprite = travelerWalkFrames[0]
        var travPhysics = idleBreathing(time: localT, amplitude: 0.015)
        var travActive = true

        if localT < 4.80 {
            let norm = clamp01(localT / 4.80)
            let p = easeOutCubic(norm)
            let speed = 1.05 * (1.0 - norm) * (1.0 - norm)
            let pushPhase = p * 12.0
            let pushIdx = coupledStrideIndex(u: p, cycles: 12.0, frameCount: travelerPushFrames.count, speed: speed)
            travX = lerpCG(-layout.margin, layout.buildStandX, p)
            travHop = strideMicroBob(u: norm, stridePhase: pushPhase)
            travSprite = travelerPushFrames[pushIdx]
            travSpeed = speed

            // Dynamic push lean proportional to growing snowball mass + rhythmic pushing heave!
            let massFactor = 0.55 + 0.45 * norm
            let pushEffort = max(0.0, 1.0 - norm * 1.08) * massFactor
            let pushPulse = sin(pushPhase * 2.0 * .pi) * sin(norm * .pi)
            travPhysics = travPhysics.composed(with: ActorPhysicsTransform(
                scaleX: CGFloat(1.0 + 0.048 * pushEffort + 0.028 * pushPulse),
                scaleY: CGFloat(1.0 - 0.048 * pushEffort - 0.028 * pushPulse),
                tiltAngle: 0.20 * pushEffort + 0.036 * pushPulse
            ))

            let ballSprite: PixelSprite = localT < 1.60 ? snowballSmallSprite : (localT < 3.20 ? snowballMediumSprite : snowballLargeSprite)
            let bw = CGFloat(ballSprite.width) * px
            let bh = CGFloat(ballSprite.height) * px
            let rollBob = CGFloat(abs(sin(p * 12.0 * .pi)) * 0.55 * sin(norm * .pi)) * px
            let bx = travX + 17.5 * px
            let by = iceBaseY - bh - rollBob
            // True rolling angular rotation proportional to distance traveled (`distance / radius`) + subtle soft-snow squash
            let rollAngle = Double(travX + layout.margin) / max(Double(bw * 0.5), 2.5)
            drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.46, isDark: isDark)
            drawIceReflection(ballSprite, in: &context, originX: bx, baselineY: iceBaseY, hopHeight: rollBob, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(ballSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark, rotationAngle: rollAngle, scaleX: 1.03, scaleY: 0.97)
        } else if localT < 5.55 {
            let norm = clamp01((localT - 4.80) / 0.75)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 3.5
            let walkIdx = coupledStrideIndex(u: u, cycles: 3.5, frameCount: travelerWalkFrames.count, speed: max(0.30, sin(norm * .pi)))
            travX = lerpCG(layout.buildStandX, layout.buildStandX - 18.0 * px, u)
            travHop = strideMicroBob(u: norm, stridePhase: walkPhase)
            travFlipX = u < 0.85
            travSprite = travelerWalkFrames[walkIdx]
            travSpeed = 0.65 * sin(norm * .pi)
            travPhysics = travPhysics.composed(with: ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: -0.10 * sin(norm * .pi)))
                .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
        } else if localT < 7.40 {
            if localT < 6.70 {
                let norm = clamp01((localT - 5.55) / 1.15)
                let u = easeInOutCubic(norm)
                let pushPhase = u * 5.0
                let pushIdx = coupledStrideIndex(u: u, cycles: 5.0, frameCount: travelerPushFrames.count, speed: max(0.30, sin(norm * .pi)))
                travX = lerpCG(layout.buildStandX - 18.0 * px, layout.buildStandX, u)
                travHop = strideMicroBob(u: norm, stridePhase: pushPhase)
                travSprite = travelerPushFrames[pushIdx]
                travSpeed = 0.60 * sin(norm * .pi)
                let env = sin(norm * .pi)
                let pulse = sin(pushPhase * 2.0 * .pi) * env
                travPhysics = travPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.045 * env + 0.026 * pulse),
                    scaleY: CGFloat(1.0 - 0.045 * env - 0.026 * pulse),
                    tiltAngle: 0.16 * env + 0.032 * pulse
                ))
                let bw = CGFloat(snowballMediumSprite.width) * px
                let bh = CGFloat(snowballMediumSprite.height) * px
                let bx = travX + 17.5 * px
                let rollAngle = Double(travX - (layout.buildStandX - 18.0 * px)) / max(Double(bw * 0.5), 2.5)
                drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.44, isDark: isDark)
                drawSprite(snowballMediumSprite, in: &context, originX: bx, originY: iceBaseY - bh, maxWidth: w, flipX: false, isDark: isDark, rotationAngle: rollAngle, scaleX: 1.02, scaleY: 0.98)
            } else {
                // Anticipation crouch (`0..0.22`) -> upward heave toss -> ballistic gravity snowball arc!
                let rawU = clamp01((localT - 6.70) / 0.70)
                travX = layout.buildStandX
                if rawU < 0.22 {
                    travSprite = travelerCrouchSprite
                    travPhysics = travPhysics.composed(with: anticipationCrouch(norm: rawU / 0.22, squash: 0.095, leanBack: 0.09, facingRight: true))
                    drawSprite(snowballMediumSprite, in: &context, originX: layout.buildStandX + 17.5 * px, originY: iceBaseY - CGFloat(snowballMediumSprite.height) * px, maxWidth: w, flipX: false, isDark: isDark, scaleX: 1.04, scaleY: 0.96)
                } else {
                    let tossU = (rawU - 0.22) / 0.78
                    travSprite = travelerLiftSprite
                    let heaveEnv = sin(tossU * .pi)
                    travPhysics = travPhysics.composed(with: ActorPhysicsTransform(
                        scaleX: CGFloat(1.0 - 0.055 * heaveEnv),
                        scaleY: CGFloat(1.0 + 0.065 * heaveEnv),
                        tiltAngle: 0.13 * heaveEnv
                    ))
                    let pt = lerpPoint(CGPoint(x: layout.buildStandX + 17.5 * px, y: iceBaseY - 11.0 * px), CGPoint(x: layout.snowmanCenterX - 5.5 * px, y: iceBaseY - 16.0 * px), CGFloat(tossU))
                    let ballStretch = 0.05 * abs(1.0 - 2.0 * tossU)
                    drawSprite(snowballMediumSprite, in: &context, originX: pt.x, originY: pt.y - parabolicArc(tossU, peak: 5.2 * px), maxWidth: w, flipX: false, isDark: isDark, rotationAngle: tossU * 1.4, scaleX: CGFloat(1.0 - ballStretch), scaleY: CGFloat(1.0 + ballStretch))
                }
            }
        } else if localT < 9.40 {
            if localT < 8.10 {
                let norm = clamp01((localT - 7.40) / 0.70)
                let u = easeInOutCubic(norm)
                let walkPhase = u * 3.2
                let walkIdx = coupledStrideIndex(u: u, cycles: 3.2, frameCount: travelerWalkFrames.count, speed: max(0.30, sin(norm * .pi)))
                travX = lerpCG(layout.buildStandX, layout.buildStandX - 11.0 * px, u)
                travHop = strideMicroBob(u: norm, stridePhase: walkPhase)
                travFlipX = u < 0.80
                travSprite = travelerWalkFrames[walkIdx]
                travSpeed = 0.55 * sin(norm * .pi)
                travPhysics = travPhysics.composed(with: ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: -0.095 * sin(norm * .pi)))
                    .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
            } else if localT < 8.75 {
                let norm = clamp01((localT - 8.10) / 0.65)
                let u = easeInOutCubic(norm)
                let pushPhase = u * 2.8
                let pushIdx = coupledStrideIndex(u: u, cycles: 2.8, frameCount: travelerPushFrames.count, speed: max(0.30, sin(norm * .pi)))
                travX = lerpCG(layout.buildStandX - 11.0 * px, layout.buildStandX + 1.0 * px, u)
                travHop = strideMicroBob(u: norm, stridePhase: pushPhase)
                travSprite = travelerPushFrames[pushIdx]
                travSpeed = 0.55 * sin(norm * .pi)
                let env = sin(norm * .pi)
                travPhysics = travPhysics.composed(with: ActorPhysicsTransform(
                    scaleX: CGFloat(1.0 + 0.036 * env),
                    scaleY: CGFloat(1.0 - 0.036 * env),
                    tiltAngle: 0.13 * env
                ))
                let bw = CGFloat(snowballSmallSprite.width) * px
                let rollAngle = Double(travX - (layout.buildStandX - 11.0 * px)) / max(Double(bw * 0.5), 2.0)
                drawSprite(snowballSmallSprite, in: &context, originX: travX + 17.5 * px, originY: iceBaseY - CGFloat(snowballSmallSprite.height) * px, maxWidth: w, flipX: false, isDark: isDark, rotationAngle: rollAngle)
            } else {
                // Anticipation crouch -> springy hop-lift placing snowman head!
                let rawU = clamp01((localT - 8.75) / 0.65)
                travX = layout.buildStandX + 1.0 * px
                if rawU < 0.22 {
                    travSprite = travelerCrouchSprite
                    travPhysics = travPhysics.composed(with: anticipationCrouch(norm: rawU / 0.22, squash: 0.09, leanBack: 0.08, facingRight: true))
                    drawSprite(snowballSmallSprite, in: &context, originX: travX + 17.0 * px, originY: iceBaseY - CGFloat(snowballSmallSprite.height) * px, maxWidth: w, flipX: false, isDark: isDark)
                } else {
                    let tossU = (rawU - 0.22) / 0.78
                    travHop = parabolicArc(tossU, peak: 2.8 * px)
                    travHopVy = CGFloat((1.0 - 2.0 * tossU) * 1.8)
                    travSprite = travelerLiftSprite
                    let stretch = 0.07 * sin(tossU * .pi)
                    travPhysics = travPhysics.composed(with: ActorPhysicsTransform(
                        scaleX: CGFloat(1.0 - stretch),
                        scaleY: CGFloat(1.0 + stretch),
                        tiltAngle: 0.11 * sin(tossU * .pi)
                    ))
                    let pt = lerpPoint(CGPoint(x: travX + 16.5 * px, y: iceBaseY - 11.0 * px), CGPoint(x: layout.snowmanCenterX - 4.0 * px, y: iceBaseY - 19.0 * px), CGFloat(tossU))
                    drawSprite(snowballSmallSprite, in: &context, originX: pt.x, originY: pt.y - parabolicArc(tossU, peak: 4.5 * px), maxWidth: w, flipX: false, isDark: isDark, rotationAngle: tossU * 1.8)
                }
            }
        } else if localT < 11.80 {
            // Smooth easeInOutCubic step from +1.0*px to +2.5*px + springy reach to place top hat & crimson scarf
            let stepU = easeInOutCubic(clamp01((localT - 9.40) / 0.45))
            travX = lerpCG(layout.buildStandX + 1.0 * px, layout.buildStandX + 2.5 * px, stepU)
            travSprite = (localT >= 9.95 && localT < 11.75) ? travelerLiftSprite : travelerWalkFrames[0]
            if localT >= 9.40 && localT < 9.85 {
                travPhysics = travPhysics.composed(with: landingSquash(elapsed: localT - 9.40, strength: 0.085, damping: 10.0, omega: 20.0))
            } else if localT >= 9.95 && localT < 10.65 {
                let hu = (localT - 9.95) / 0.70
                travHop = parabolicArc(hu, peak: 2.3 * px)
                travHopVy = CGFloat((1.0 - 2.0 * hu) * 1.5)
                let st = 0.06 * sin(hu * .pi)
                travPhysics = travPhysics.composed(with: ActorPhysicsTransform(scaleX: CGFloat(1.0 - st), scaleY: CGFloat(1.0 + st), tiltAngle: 0.09 * sin(hu * .pi)))
            } else if localT >= 10.85 && localT < 11.78 {
                let sw = easeInOutCubic((localT - 10.85) / 0.93)
                travPhysics.tiltAngle += 0.10 * sin(sw * .pi)
                let sx = lerpCG(travX + 15.0 * px, layout.snowmanOriginX + 5.5 * px, sw)
                let sy = layout.snowmanOriginY + 9.5 * px - CGFloat(sin(sw * .pi) * 1.4) * px
                fillFinePixel(in: &context, x: sx, y: sy, width: 7.0 * px, height: 2.0 * px, color: Color(hex: 0xDF898F))
                fillFinePixel(in: &context, x: sx + 1.0 * px, y: sy + 1.5 * px, width: 5.0 * px, height: 1.0 * px, color: Color(hex: 0x8A3E4A))
            }
        } else if localT < 15.20 {
            // Exact 4 physical celebratory hop cycles (anticipation crouch -> vertical stretch -> landing squash!)
            let u = easeOutCubic(min(1.0, (localT - 11.80) / 0.65))
            travX = lerpCG(layout.buildStandX + 2.5 * px, layout.buildStandX - 9.0 * px, u)
            travSprite = travelerJumpSprite
            let h = physicalDecayedHops(u: (localT - 11.80) / (15.20 - 11.80), cycles: 4.0, height: 4.2 * px)
            travHop = h.hop
            travHopVy = h.vy
            travPhysics = h.physics
            travSpeed = 0.50 * (1.0 - 0.6 * clamp01((localT - 11.80) / 3.40))
        } else if localT < 16.70 {
            travX = layout.buildStandX - 9.0 * px
            let wTick = Int(floor((localT - 15.20) * 6.5)) % max(1, travelerWaveFrames.count)
            travSprite = travelerWaveFrames[wTick]
            travSpeed = 0.15
            let wt = localT - 15.20
            let waveEnv = sin(clamp01(wt / 1.50) * .pi)
            travPhysics.tiltAngle += sin(wt * 5.2) * 0.048 * waveEnv
        } else if localT < 21.55 {
            // Traveler strolls off RIGHT edge beside the hopping living snowman with velocity-derived lean & stride bounce!
            let norm = clamp01((localT - 16.70) / 4.75)
            let u = easeInCubic(norm)
            let speed = 0.28 + 0.95 * norm * norm
            let walkPhase = u * 13.0
            let walkIdx = coupledStrideIndex(u: u, cycles: 13.0, frameCount: travelerWalkFrames.count, speed: speed)
            travX = lerpCG(layout.buildStandX - 9.0 * px, w + layout.margin + 12.0 * px, u)
            travHop = strideMicroBob(u: norm, stridePhase: walkPhase)
            travSprite = travelerWalkFrames[walkIdx]
            travSpeed = speed
            let lean = (0.04 + 0.12 * norm) * easeOutCubic(clamp01(norm * 4.0))
            travPhysics = travPhysics.composed(with: ActorPhysicsTransform(scaleX: 1.0, scaleY: 1.0, tiltAngle: lean))
                .composed(with: strideSquash(u: norm, stridePhase: walkPhase))
        } else {
            travActive = false
        }

        if travActive {
            let travY = iceBaseY - layout.travH - travHop
            let shadowScale = max(0.62, 1.0 - Double(travHop / px) * 0.08)
            drawContactShadow(in: &context, centerX: travX + 9.5 * px, baselineY: iceBaseY, radiusX: 8.0 * px * CGFloat(shadowScale) * travPhysics.scaleX, opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(travSprite, in: &context, originX: travX, baselineY: iceBaseY, hopHeight: travHop, maxWidth: w, flipX: travFlipX, isDark: isDark, scaleX: travPhysics.scaleX, scaleY: travPhysics.scaleY, tiltAngle: travPhysics.tiltAngle)

            if localT < 10.85 {
                let scarfX = travFlipX ? (travX + 12.5 * px) : (travX + 7.5 * px)
                let leanShiftX = CGFloat(sin(travPhysics.tiltAngle)) * 10.0 * px
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: scarfX + leanShiftX,
                    anchorY: travY + 10.5 * px + (1.0 - travPhysics.scaleY) * 10.0 * px,
                    trailDir: travFlipX ? 1.0 : -1.0,
                    speed: travSpeed,
                    time: localT,
                    highlight: Color(hex: 0xDF898F),
                    shadow: Color(hex: 0xBE5E68),
                    segments: 4,
                    opacity: 0.92,
                    verticalVelocity: travHopVy
                )
            }
            drawSprite(travSprite, in: &context, originX: travX, originY: travY, maxWidth: w, flipX: travFlipX, isDark: isDark, scaleX: travPhysics.scaleX, scaleY: travPhysics.scaleY, tiltAngle: travPhysics.tiltAngle)
        }

        // 4. Tier Snow-Dust Sparkles & Emotes
        if localT >= 4.80 && localT < 5.50 {
            drawSparkleBurst(in: &context, centerX: layout.snowmanCenterX, centerY: iceBaseY - 4.0 * px, progress: (localT - 4.80) / 0.70, radius: 11.0 * px, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8D4EA))
        }
        if localT >= 7.40 && localT < 8.10 {
            drawSparkleBurst(in: &context, centerX: layout.snowmanCenterX, centerY: iceBaseY - 10.5 * px, progress: (localT - 7.40) / 0.70, radius: 12.0 * px, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8D4EA))
        }
        if localT >= 9.40 && localT < 10.10 {
            drawSparkleBurst(in: &context, centerX: layout.snowmanCenterX, centerY: iceBaseY - 16.5 * px, progress: (localT - 9.40) / 0.70, radius: 12.0 * px, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8D4EA))
        }
        if localT >= 11.80 && localT < 13.10 {
            drawSparkleBurst(in: &context, centerX: layout.snowmanCenterX, centerY: layout.snowmanOriginY + 10.5 * px, progress: (localT - 11.80) / 1.30, radius: 18.0 * px, primary: Color(hex: 0xE0B865), secondary: Color(hex: 0xE69CB6))
        }
        if localT >= 12.00 && localT < 15.20 {
            drawEmote(emoteHeartSprite, in: &context, anchorX: layout.snowmanCenterX + 11.0 * px, anchorTopY: layout.snowmanOriginY + 9.0 * px, maxWidth: w, phase: localT - 12.00, isDark: isDark)
        }
        if localT >= 11.90 && localT < 15.10 && travActive {
            let travTopY = iceBaseY - layout.travH - travHop
            drawEmote(localT < 13.00 ? emoteExclaimGold : emoteHeartSprite, in: &context, anchorX: travX + 9.5 * px, anchorTopY: travTopY, maxWidth: w, phase: localT - 11.90, isDark: isDark)
        }
        if localT >= 15.40 && localT < 18.80 && travActive {
            let travTopY = iceBaseY - layout.travH - travHop
            drawEmote(emoteMusicSprite, in: &context, anchorX: travX + 9.5 * px, anchorTopY: travTopY, maxWidth: w, phase: localT - 15.40, isDark: isDark)
        }
    }

    // MARK: Shared Grounding, Foot-Anchored Physics Transforms, Warm Lantern Spill, Reflections & Pixel Primitives

    /// Zero-allocation foot-anchored (`bottom-center` pivot) physical deformation state for characters & props.
    /// `tiltAngle` is in radians (positive = lean right / clockwise around the planted feet).
    private struct ActorPhysicsTransform {
        var scaleX: CGFloat = 1.0
        var scaleY: CGFloat = 1.0
        var tiltAngle: Double = 0.0

        static let identity = ActorPhysicsTransform()

        var isNeutral: Bool {
            abs(scaleX - 1.0) < 0.0005 && abs(scaleY - 1.0) < 0.0005 && abs(tiltAngle) < 0.0005
        }

        func composed(with other: ActorPhysicsTransform) -> ActorPhysicsTransform {
            ActorPhysicsTransform(
                scaleX: min(max(scaleX * other.scaleX, 0.72), 1.30),
                scaleY: min(max(scaleY * other.scaleY, 0.78), 1.24),
                tiltAngle: min(max(tiltAngle + other.tiltAngle, -0.52), 0.52)
            )
        }
    }

    private static func drawGroundedActor(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        x: CGFloat,
        baselineY: CGFloat,
        hop: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        scaleX: CGFloat = 1.0,
        scaleY: CGFloat = 1.0,
        tiltAngle: Double = 0.0
    ) {
        let w = CGFloat(sprite.width) * px
        let h = CGFloat(sprite.height) * px
        let drawY = baselineY - h - hop
        let shadowScale = max(0.62, 1.0 - Double(hop / px) * 0.08)
        let footXScale = max(0.75, min(1.25, abs(scaleX)))

        drawContactShadow(
            in: &context,
            centerX: x + w * 0.45,
            baselineY: baselineY,
            radiusX: 8.5 * px * CGFloat(shadowScale) * footXScale,
            opacityScale: shadowScale,
            isDark: isDark
        )
        drawIceReflection(
            sprite,
            in: &context,
            originX: x,
            baselineY: baselineY,
            hopHeight: hop,
            maxWidth: maxWidth,
            flipX: flipX,
            isDark: isDark,
            scaleX: scaleX,
            scaleY: scaleY,
            tiltAngle: tiltAngle
        )
        drawSprite(
            sprite,
            in: &context,
            originX: x,
            originY: drawY,
            maxWidth: maxWidth,
            flipX: flipX,
            isDark: isDark,
            scaleX: scaleX,
            scaleY: scaleY,
            tiltAngle: tiltAngle
        )
    }

    private static func drawGroundedActor(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        x: CGFloat,
        baselineY: CGFloat,
        hop: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        physics: ActorPhysicsTransform
    ) {
        drawGroundedActor(
            sprite,
            in: &context,
            x: x,
            baselineY: baselineY,
            hop: hop,
            maxWidth: maxWidth,
            flipX: flipX,
            isDark: isDark,
            scaleX: physics.scaleX,
            scaleY: physics.scaleY,
            tiltAngle: physics.tiltAngle
        )
    }

    /// Warm amber lantern glow spill cast onto the ice beside the pitched fishing tent doorway.
    private static func drawWarmLanternGlow(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        intensity: Double,
        time: Double,
        isDark: Bool
    ) {
        guard intensity > 0.02 else { return }
        let flicker = 0.94 + 0.06 * sin(time * 18.0)
        let k = intensity * flicker

        let outerColor = Color(hex: 0xE09C58).opacity((isDark ? 0.28 : 0.19) * k)
        let midColor = Color(hex: 0xE8BE6E).opacity((isDark ? 0.38 : 0.27) * k)
        let coreColor = Color(hex: 0xF6E8B1).opacity((isDark ? 0.46 : 0.34) * k)

        let outer = CGRect(x: centerX - 15.0 * px, y: baselineY - 3.0 * px, width: 30.0 * px, height: 7.5 * px)
        let mid = CGRect(x: centerX - 9.5 * px, y: baselineY - 2.0 * px, width: 19.0 * px, height: 5.0 * px)
        let core = CGRect(x: centerX - 4.5 * px, y: baselineY - 1.2 * px, width: 9.0 * px, height: 2.8 * px)

        context.fill(Path(ellipseIn: outer), with: .color(outerColor))
        context.fill(Path(ellipseIn: mid), with: .color(midColor))
        context.fill(Path(ellipseIn: core), with: .color(coreColor))
    }

    private static func drawPixelIceHole(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        alpha: Double,
        localT: Double,
        isDark: Bool
    ) {
        let rimColor = (isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)).opacity(0.72 * alpha)
        let waterOuter = (isDark ? Color(hex: 0x0C2844) : Color(hex: 0x26547C)).opacity(0.80 * alpha)
        let waterCore = (isDark ? Color(hex: 0x071A30) : Color(hex: 0x16395B)).opacity(0.88 * alpha)

        fillFinePixel(in: &context, x: centerX - 9.0 * px, y: centerY - 2.5 * px, width: 18.0 * px, height: 5.0 * px, color: rimColor)
        fillFinePixel(in: &context, x: centerX - 11.0 * px, y: centerY - 1.5 * px, width: 22.0 * px, height: 3.0 * px, color: rimColor)

        fillFinePixel(in: &context, x: centerX - 8.0 * px, y: centerY - 2.0 * px, width: 16.0 * px, height: 4.0 * px, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 9.5 * px, y: centerY - 1.0 * px, width: 19.0 * px, height: 2.0 * px, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 6.5 * px, y: centerY - 1.0 * px, width: 13.0 * px, height: 2.0 * px, color: waterCore)

        let rippleOffset = CGFloat(sin(localT * 4.5) * 2.0) * px
        let glintColor = Color(hex: 0x9BDCE6).opacity(0.56 * alpha)
        fillFinePixel(in: &context, x: centerX - 3.5 * px + rippleOffset, y: centerY - 0.5 * px, width: 3.0 * px, height: 1.0 * px, color: glintColor)
    }

    /// Renders a subtle vertically-flipped glossy ice reflection beneath grounded characters & props
    /// using a `2×` pre-baked `CGImage` composited with hardware bilinear `.interpolation(.low)` at sub-pixel origins.
    private static func drawIceReflection(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        hopHeight: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0,
        scaleX: CGFloat = 1.0,
        scaleY: CGFloat = 1.0,
        tiltAngle: Double = 0.0
    ) {
        let hopFade = max(0.0, 1.0 - Double(hopHeight / px) * 0.085)
        let baseAlpha = (isDark ? 0.12 : 0.09) * opacity * hopFade
        guard baseAlpha > 0.01 else { return }

        let drawW = CGFloat(sprite.width) * px
        if originX + drawW < 0 || originX > maxWidth { return }

        let reflectionRows = min(9, sprite.height)
        guard reflectionRows > 0,
              let cgImage = sprite.cachedReflectionImage(forPalette: isDark) else {
            return
        }

        let gapY = hopHeight * 0.32
        let refY = baselineY + 0.4 * px + gapY
        let refH = CGFloat(reflectionRows) * 0.45 * px + 0.10 * px

        var ctx = context
        ctx.opacity *= baseAlpha
        let image = Image(decorative: cgImage, scale: 2.0).interpolation(.low)
        let isNeutral = abs(scaleX - 1.0) < 0.0005 && abs(scaleY - 1.0) < 0.0005 && abs(tiltAngle) < 0.0005
        if isNeutral {
            if flipX {
                ctx.translateBy(x: originX + drawW, y: refY)
                ctx.scaleBy(x: -1, y: 1)
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: refH))
            } else {
                ctx.draw(image, in: CGRect(x: originX, y: refY, width: drawW, height: refH))
            }
        } else {
            // Mirror squash-stretch and lean gently around the top-center foot contact line
            ctx.translateBy(x: originX + drawW * 0.5, y: refY)
            if abs(tiltAngle) > 0.0005 {
                ctx.rotate(by: .radians(-tiltAngle * 0.65))
            }
            ctx.scaleBy(x: (flipX ? -1.0 : 1.0) * scaleX, y: scaleY)
            ctx.draw(image, in: CGRect(x: -drawW * 0.5, y: 0, width: drawW, height: refH))
        }
    }

    /// Native-VSync independent secondary scarf & ribbon physics with velocity-coupled drag & vertical bounce lag.
    private static func drawFlowingScarfTail(
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorY: CGFloat,
        trailDir: CGFloat,
        speed: Double,
        time: Double,
        highlight: Color,
        shadow: Color,
        segments: Int,
        opacity: Double,
        verticalVelocity: CGFloat = 0
    ) {
        guard opacity > 0.02 else { return }
        let clampedSpeed = min(max(speed, 0.0), 1.5)
        let freq = 6.8 + clampedSpeed * 5.2
        let stretch = (1.10 + clampedSpeed * 0.62) * Double(px)
        let droopPerSeg = max(0.08, 0.58 - clampedSpeed * 0.36) * Double(px)
        // Rising upward pulls trailing scarf tips down; falling/landing billows scarf tips upward with follow-through lag
        let clampedVy = Double(min(max(verticalVelocity, -3.2), 3.2))

        for i in 0..<segments {
            let idx = Double(i)
            let lagFactor = (idx + 0.6) / Double(max(1, segments))
            let wave = sin(time * freq - idx * 0.92) * (0.48 + clampedSpeed * 0.58) * Double(px) * (0.55 + 0.55 * lagFactor)
            let bounceLag = -clampedVy * lagFactor * lagFactor * 1.15 * Double(px)
            let sx = anchorX + trailDir * CGFloat(idx * stretch + 0.8 * Double(px))
            let sy = anchorY + CGFloat(wave + idx * droopPerSeg + bounceLag)
            let segW: CGFloat = ((i == segments - 1) ? 1.0 : 1.5) * animPx
            let segColor = (i % 2 == 0) ? highlight : shadow

            fillFinePixel(in: &context, x: sx, y: sy, width: segW, height: animPx, color: segColor.opacity(opacity))
            if i < segments - 1 {
                fillFinePixel(in: &context, x: sx, y: sy + animPx, width: segW, height: animPx * 0.5, color: shadow.opacity(opacity * 0.80))
            }
        }
    }

    /// Soft angled bottom-right cool-blue drop shadow (`rgba(30,75,120,0.18)` in Light; calibrated cool shadow in Dark)
    /// paired with a tight contact core directly under feet/skates/props.
    private static func drawContactShadow(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        radiusX: CGFloat,
        opacityScale: Double = 1.0,
        isDark: Bool
    ) {
        // Angled bottom-right cast drop shadow
        let castShadowColor = isDark
            ? Color(red: 6.0 / 255.0, green: 18.0 / 255.0, blue: 36.0 / 255.0).opacity(0.34 * opacityScale)
            : Color(red: 30.0 / 255.0, green: 75.0 / 255.0, blue: 120.0 / 255.0).opacity(0.18 * opacityScale)
        let castOval = CGRect(
            x: centerX - radiusX * 0.85 + 2.0 * px,
            y: baselineY - 0.6 * px,
            width: radiusX * 2.05,
            height: 2.8 * px
        )
        context.fill(Path(ellipseIn: castOval), with: .color(castShadowColor))

        // Crisp tight contact core right under the feet/runners
        let coreShadowColor = isDark
            ? Color(red: 4.0 / 255.0, green: 12.0 / 255.0, blue: 24.0 / 255.0).opacity(0.22 * opacityScale)
            : Color(red: 30.0 / 255.0, green: 75.0 / 255.0, blue: 120.0 / 255.0).opacity(0.11 * opacityScale)
        let coreOval = CGRect(
            x: centerX - radiusX * 0.62,
            y: baselineY - 1.0 * px,
            width: radiusX * 1.24,
            height: 1.8 * px
        )
        context.fill(Path(ellipseIn: coreOval), with: .color(coreShadowColor))
    }

    private static func drawIceSpraySparks(
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        directionX: CGFloat,
        phase: Double,
        isDark: Bool
    ) {
        let sparkBase = isDark ? Color(hex: 0xD4F3FF) : Color(hex: 0xFFFFFF)
        for i in 0..<4 {
            let p = (phase * 3.4 + Double(i) * 0.26).truncatingRemainder(dividingBy: 1.0)
            let sx = originX + directionX * CGFloat(p * 7.0 + Double(i) * 1.2) * px
            let sy = baselineY - CGFloat(sin(p * .pi) * 3.8 + Double(i) * 0.6) * px
            let alpha = max(0, (1.0 - p) * (isDark ? 0.78 : 0.86))
            fillFinePixel(in: &context, x: sx, y: sy, width: animPx, height: animPx, color: sparkBase.opacity(alpha))
        }
    }

    /// Draws an organic edge-anchored hairline pixel-stepped ice crack with a dark ice-blue core
    /// paired with a 1px white specular highlight edge (static backdrop only).
    private static func drawSteppedPixelCrack(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        coreColor: Color,
        highlightColor: Color,
        seed: Int
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let jag = ((i + seed * 3) % 7 == 0) ? CGFloat((seed % 2 == 0) ? 1.0 : -1.0) : 0
            let gx = floor(start.x + dx * t + jag)
            let gy = floor(start.y + dy * t)
            let taper = 1.0 - Double(t) * 0.48
            fillFinePixel(in: &context, x: gx, y: gy, width: finePx, height: finePx, color: coreColor.opacity(taper))
            fillFinePixel(in: &context, x: gx + finePx, y: gy + finePx * 0.5, width: finePx, height: finePx, color: highlightColor.opacity(taper))
        }
    }

    /// Physical catenary rope / fishing line: sags naturally under gravity when slack (`sag > 0`)
    /// and pulls crisp & straight when taut (`sag ≈ 0`).
    private static func drawCatenaryLine(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        sag: CGFloat,
        color: Color,
        lineWidth: CGFloat = animPx
    ) {
        var path = Path()
        path.move(to: start)
        if abs(sag) < 0.08 {
            path.addLine(to: end)
        } else {
            let mid = CGPoint(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5 + sag * 2.0)
            path.addQuadCurve(to: end, control: mid)
        }
        context.stroke(path, with: .color(color), lineWidth: lineWidth)
    }

    /// Directional hockey-stop / ski-brake snow-shave burst spraying forward-opposite braking force.
    private static func drawBrakeSnowShave(
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        sprayDirX: CGFloat,
        intensity: Double,
        phase: Double,
        isDark: Bool
    ) {
        let clamped = clamp01(intensity)
        guard clamped > 0.06 else { return }
        let snowColor = isDark ? Color(hex: 0xE2F6FF) : Color(hex: 0xFFFFFF)
        let count = 6
        for i in 0..<count {
            let cycle = (phase * 4.2 + Double(i) * 0.17).truncatingRemainder(dividingBy: 1.0)
            let dist = CGFloat(easeOutCubic(cycle)) * (4.0 + CGFloat(i % 3) * 2.4 + CGFloat(clamped) * 5.0) * px
            let lift = CGFloat(sin(cycle * .pi)) * (2.6 + CGFloat(i % 2) * 1.8) * px * CGFloat(0.6 + 0.4 * clamped)
            let sx = originX + sprayDirX * dist
            let sy = baselineY - 0.8 * px - lift
            let alpha = max(0.0, (1.0 - cycle) * clamped * (isDark ? 0.82 : 0.90))
            let sz: CGFloat = (i % 2 == 0 ? 1.45 : 1.05) * animPx
            fillFinePixel(in: &context, x: sx, y: sy, width: sz, height: sz, color: snowColor.opacity(alpha))
        }
    }

    private static func drawEmote(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorTopY: CGFloat,
        maxWidth: CGFloat,
        phase: Double,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        let effectiveOpacity = opacity * 0.78
        guard effectiveOpacity > 0.02 else { return }
        let emoteScale = px * 0.82
        let popLift = CGFloat(easeOutBack(min(1.0, phase / 0.24)) * 2.0) * emoteScale
        let bob = CGFloat(sin(phase * 5.6) * 1.15) * emoteScale
        let emoteW = CGFloat(sprite.width) * emoteScale
        let emoteH = CGFloat(sprite.height) * emoteScale
        let clampedX = min(max(anchorX - emoteW * 0.5, 2.0), max(2.0, maxWidth - emoteW - 2.0))
        let clampedY = max(2.0, anchorTopY - emoteH - 1.5 * px - popLift - bob)
        drawSprite(
            sprite,
            in: &context,
            originX: clampedX,
            originY: clampedY,
            maxWidth: maxWidth,
            flipX: false,
            isDark: isDark,
            opacity: effectiveOpacity,
            scale: emoteScale
        )
    }

    private static func drawSparkleBurst(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        progress: Double,
        radius: CGFloat,
        primary: Color,
        secondary: Color
    ) {
        let p = clamp01(progress)
        let alpha = max(0, (1.0 - p) * 0.88)
        guard alpha > 0.02 else { return }
        let angles: [Double] = [-2.8, -2.25, -1.7, -1.15, -0.6, -0.1, 0.45, 2.55]
        for (idx, ang) in angles.enumerated() {
            let r = CGFloat(easeOutCubic(p)) * (radius + CGFloat(idx % 3) * 2.0 * px)
            let sx = centerX + CGFloat(cos(ang)) * r
            let sy = max(1.5, centerY + CGFloat(sin(ang)) * r * 0.68)
            let color = (idx % 2 == 0 ? primary : secondary).opacity(alpha)
            let size: CGFloat = ((idx % 3 == 0) ? 1.8 : 1.3) * animPx
            fillFinePixel(in: &context, x: sx, y: sy, width: size, height: size, color: color)
        }
    }

    private static func drawSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0,
        scale: CGFloat = px,
        rotationAngle: Double = 0.0,
        scaleX: CGFloat = 1.0,
        scaleY: CGFloat = 1.0,
        tiltAngle: Double = 0.0
    ) {
        let recessedAlpha: Double = isDark ? 0.94 : 0.90
        let effectiveOpacity = opacity * recessedAlpha
        guard effectiveOpacity > 0.01 else { return }
        let drawW = CGFloat(sprite.width) * scale
        let drawH = CGFloat(sprite.height) * scale
        let hasCenterRot = abs(rotationAngle) > 0.0001
        let hasFootTransform = abs(scaleX - 1.0) > 0.0005 || abs(scaleY - 1.0) > 0.0005 || abs(tiltAngle) > 0.0005
        let pad: CGFloat = (hasCenterRot || hasFootTransform) ? max(drawW, drawH) * 0.6 : 0
        if originX + drawW + pad < 0 || originX - pad > maxWidth { return }
        guard let cgImage = sprite.cachedImage(forPalette: isDark) else { return }

        var ctx = context
        ctx.opacity *= effectiveOpacity
        let image = Image(decorative: cgImage, scale: 2.0).interpolation(.low)
        if hasCenterRot {
            // Center-pivot rotation for tumbling/leaping airborne props (fish, boot, rolling snowball)
            let cx = originX + drawW * 0.5
            let cy = originY + drawH * 0.5
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: .radians(rotationAngle))
            let sx = (flipX ? -1.0 : 1.0) * scaleX
            if abs(sx - 1.0) > 0.0005 || abs(scaleY - 1.0) > 0.0005 {
                ctx.scaleBy(x: sx, y: scaleY)
            }
            ctx.draw(image, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
        } else if hasFootTransform {
            // Foot-anchored (`bottom-center` pivot) squash-stretch & physics lean so feet stay planted on the ice
            let footX = originX + drawW * 0.5
            let footY = originY + drawH
            ctx.translateBy(x: footX, y: footY)
            if abs(tiltAngle) > 0.0005 {
                ctx.rotate(by: .radians(tiltAngle))
            }
            let sx = (flipX ? -1.0 : 1.0) * scaleX
            if abs(sx - 1.0) > 0.0005 || abs(scaleY - 1.0) > 0.0005 {
                ctx.scaleBy(x: sx, y: scaleY)
            }
            ctx.draw(image, in: CGRect(x: -drawW * 0.5, y: -drawH, width: drawW, height: drawH))
        } else if flipX {
            ctx.translateBy(x: originX + drawW, y: originY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: drawH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
        }
    }

    private static func drawFrostSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        flipX: Bool,
        flipY: Bool,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        for span in sprite.spans {
            let localX = flipX ? (sprite.width - span.x - span.length) : span.x
            let localY = flipY ? (sprite.height - 1 - span.y) : span.y
            let rx = originX + CGFloat(localX) * finePx
            let ry = originY + CGFloat(localY) * finePx
            context.fill(
                Path(CGRect(x: rx, y: ry, width: CGFloat(span.length) * finePx, height: finePx)),
                with: .color(resolveFrostColor(span.colorKey, isDark: isDark, isHighContrast: isHighContrast))
            )
        }
    }

    private static func fillFinePixel(
        in context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        color: Color
    ) {
        context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
    }

    /// Snaps static backdrop origins (`drawGlassFrostAndCracks` only) to `@2x` Retina `0.5pt` increments.
    private static func snapToRetina(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() * 0.5
    }

    private static func clamp01(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    /// Standard Hermite smoothstep mapping `[edge0, edge1] -> [0, 1]` (also supports inverted edges `edge0 > edge1`).
    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let denom = edge1 - edge0
        guard abs(denom) > 0.000001 else { return x >= edge1 ? 1.0 : 0.0 }
        let t = clamp01((x - edge0) / denom)
        return t * t * (3.0 - 2.0 * t)
    }

    /// Exact constant-gravity parabolic arc peaking at `peak` when `u == 0.5`.
    private static func parabolicArc(_ u: Double, peak: CGFloat) -> CGFloat {
        let c = clamp01(u)
        return 4.0 * peak * CGFloat(c * (1.0 - c))
    }

    /// Damped harmonic spring response `exp(-damping * t) * cos(omega * t)` for physical bounce/buoyancy settlement.
    private static func dampedSpring(elapsed: Double, damping: Double, omega: Double) -> Double {
        guard elapsed >= 0 else { return 0 }
        let decay = exp(-damping * elapsed)
        if decay < 0.0015 { return 0 }
        return decay * cos(omega * elapsed)
    }

    /// C¹-smooth landing compression (`scaleX > 1, scaleY < 1`) that compresses rapidly on impact
    /// and settles back to `(1, 1)` via underdamped spring oscillation (`sin` onset ensures `0` snap at `t == 0`).
    private static func landingSquash(
        elapsed: Double,
        strength: Double = 0.12,
        damping: Double = 9.0,
        omega: Double = 21.0
    ) -> ActorPhysicsTransform {
        guard elapsed > 0 else { return .identity }
        let decay = exp(-damping * elapsed)
        guard decay > 0.002 else { return .identity }
        // Fast onset ramp into damped cosine settle so impact hits full squash cleanly within ~0.045s
        let onset = 1.0 - exp(-elapsed * 52.0)
        let s = strength * onset * decay * cos(omega * elapsed)
        return ActorPhysicsTransform(
            scaleX: CGFloat(1.0 + s),
            scaleY: CGFloat(1.0 - s),
            tiltAngle: 0
        )
    }

    /// Smooth anticipation weight-shift crouch & backward lean (`norm ∈ [0, 1]`, vanishes cleanly at `0` and `1`).
    private static func anticipationCrouch(
        norm: Double,
        squash: Double = 0.07,
        leanBack: Double = 0.09,
        facingRight: Bool = true
    ) -> ActorPhysicsTransform {
        let env = sin(clamp01(norm) * .pi)
        let dir: Double = facingRight ? -1.0 : 1.0
        return ActorPhysicsTransform(
            scaleX: CGFloat(1.0 + squash * env),
            scaleY: CGFloat(1.0 - squash * env),
            tiltAngle: dir * leanBack * env
        )
    }

    /// Volume-preserving gentle idle breathing (`±1.5% scaleY`) so standing actors never look like frozen cardboard.
    private static func idleBreathing(
        time: Double,
        phaseOffset: Double = 0.0,
        amplitude: Double = 0.015
    ) -> ActorPhysicsTransform {
        let b = sin(time * 2.4 + phaseOffset) * amplitude
        return ActorPhysicsTransform(
            scaleX: CGFloat(1.0 - b * 0.55),
            scaleY: CGFloat(1.0 + b),
            tiltAngle: 0
        )
    }

    /// Physical 3-phase hop cycle (`phase ∈ [0, 1]`):
    ///   `0.00..0.16`: anticipation crouch (`hop = 0`, `scaleX > 1, scaleY < 1`)
    ///   `0.16..0.84`: true gravity parabola (`v0*t - 0.5*g*t²`) with velocity-coupled vertical stretch
    ///   `0.84..1.00`: landing impact compression smoothly blending into the next cycle's crouch!
    private static func physicalHopCycle(
        phase: Double,
        peakHeight: CGFloat,
        squashStrength: Double = 0.10,
        leanForward: Double = 0.0
    ) -> (hop: CGFloat, vy: CGFloat, physics: ActorPhysicsTransform) {
        let wrapped = phase.truncatingRemainder(dividingBy: 1.0)
        let p = wrapped < 0 ? wrapped + 1.0 : wrapped
        if p < 0.16 {
            let c = p / 0.16
            let env = sin(c * .pi * 0.5) // ramps smoothly into takeoff crouch
            let s = squashStrength * (0.45 + 0.55 * env)
            return (0, 0, ActorPhysicsTransform(scaleX: CGFloat(1.0 + s), scaleY: CGFloat(1.0 - s), tiltAngle: leanForward * 0.45))
        } else if p < 0.84 {
            let u = (p - 0.16) / 0.68
            let hop = 4.0 * peakHeight * CGFloat(u * (1.0 - u))
            // Normalized vertical velocity (+1 at launch, 0 at apex, -1 at touchdown)
            let vyNorm = 1.0 - 2.0 * u
            let stretch = 0.08 * abs(vyNorm) * sin(u * .pi)
            // Transition smoothly out of crouch at launch and into impact at touchdown
            let edgeBlend = min(1.0, min(u, 1.0 - u) / 0.12)
            let baseSquash = (1.0 - edgeBlend) * squashStrength * 0.45
            let sx = 1.0 - stretch + baseSquash
            let sy = 1.0 + stretch - baseSquash
            return (hop, CGFloat(vyNorm * 2.2), ActorPhysicsTransform(scaleX: CGFloat(sx), scaleY: CGFloat(sy), tiltAngle: leanForward * (0.7 + 0.4 * vyNorm)))
        } else {
            let c = (p - 0.84) / 0.16
            let env = sin(c * .pi)
            let s = squashStrength * (0.45 + 0.72 * env)
            return (0, -0.35 * CGFloat(1.0 - c), ActorPhysicsTransform(scaleX: CGFloat(1.0 + s), scaleY: CGFloat(1.0 - s), tiltAngle: leanForward * 0.35))
        }
    }

    /// Physical decayed integer victory hops (`u ∈ [0, 1]`, exact `cycles` hops returning cleanly to `0` at `u = 1`).
    private static func physicalDecayedHops(
        u: Double,
        cycles: Double,
        height: CGFloat
    ) -> (hop: CGFloat, vy: CGFloat, physics: ActorPhysicsTransform) {
        let c = clamp01(u)
        let decay = pow(1.0 - c, 0.65)
        let cyclePos = c * cycles
        let phase = cyclePos.truncatingRemainder(dividingBy: 1.0)
        // Smoothly vanish squash/stretch at start (`c == 0`) and end (`c == 1`) for C¹ continuity
        let edgeEnv = sin(c * .pi)
        let sample = physicalHopCycle(
            phase: phase,
            peakHeight: height * CGFloat(decay),
            squashStrength: 0.10 * decay * min(1.0, edgeEnv * 4.0)
        )
        return sample
    }

    /// Exponential ice-friction deceleration curve normalized onto `[0, 1]`:
    /// starts briskly and glides naturally under low kinetic ice friction (`drag`).
    private static func iceGlideOut(_ t: Double, drag: Double = 2.6) -> Double {
        let u = clamp01(t)
        let denom = 1.0 - exp(-drag)
        guard denom > 0.0001 else { return u }
        return (1.0 - exp(-drag * u)) / denom
    }

    /// C¹-continuous cubic Hermite interpolation over `t ∈ [0, 1]` with explicit endpoint derivatives `v0`, `v1` (in units per normalized `t`).
    private static func hermiteCG(_ p0: CGFloat, _ p1: CGFloat, v0: CGFloat, v1: CGFloat, t: Double) -> CGFloat {
        let u = CGFloat(clamp01(t))
        let u2 = u * u
        let u3 = u2 * u
        let h00 = 2.0 * u3 - 3.0 * u2 + 1.0
        let h10 = u3 - 2.0 * u2 + u
        let h01 = -2.0 * u3 + 3.0 * u2
        let h11 = u3 - u2
        return h00 * p0 + h10 * v0 + h01 * p1 + h11 * v1
    }

    /// Smooth C¹ velocity & acceleration central finite difference for deriving natural lean & brake-carve physics.
    private static func sampleKinematics(
        at t: Double,
        dt: Double = 0.04,
        position: (Double) -> CGFloat
    ) -> (vx: Double, ax: Double) {
        let xm = position(t - dt)
        let x0 = position(t)
        let xp = position(t + dt)
        let vx = Double(xp - xm) / (2.0 * dt)
        let ax = Double(xp - 2.0 * x0 + xm) / (dt * dt)
        return (vx, ax)
    }

    /// Maps horizontal velocity `vx` and acceleration `ax` (in points/sec, points/sec²) into an authentic
    /// ice-skating / alpine-skiing torso lean angle (leans forward into acceleration/cruise, leans BACK when braking!).
    private static func velocityDerivedLean(
        vx: Double,
        ax: Double,
        velGain: Double = 0.0042,
        accGain: Double = 0.0018,
        maxRadians: Double = 0.23
    ) -> Double {
        let raw = vx * velGain + ax * accGain
        return min(max(raw, -maxRadians), maxRadians)
    }

    /// Continuous velocity-coupled sinusoidal stride micro-bob windowed to `0` at segment endpoints.
    private static func strideMicroBob(u: Double, stridePhase: Double) -> CGFloat {
        let env = sin(clamp01(u) * .pi)
        return CGFloat(env * abs(sin(stridePhase * .pi)) * 0.35) * px
    }

    /// Subtle stride knee-compression squash synced to footsteps (`0` at segment endpoints).
    private static func strideSquash(u: Double, stridePhase: Double, strength: Double = 0.028) -> ActorPhysicsTransform {
        let env = sin(clamp01(u) * .pi)
        let pulse = sin(stridePhase * 2.0 * .pi) * strength * env
        return ActorPhysicsTransform(scaleX: CGFloat(1.0 + pulse), scaleY: CGFloat(1.0 - pulse), tiltAngle: 0)
    }

    /// Velocity-coupled stride frame index from monotonic eased segment progress `u` (`0...1`).
    private static func coupledStrideIndex(u: Double, cycles: Double, frameCount: Int, speed: Double) -> Int {
        guard frameCount > 1, speed >= 0.22 else { return 0 }
        let idx = Int(floor(max(0.0, u) * cycles)) % frameCount
        return idx < 0 ? idx + frameCount : idx
    }

    private static func easeOutCubic(_ t: Double) -> Double {
        let u = 1.0 - clamp01(t)
        return 1.0 - u * u * u
    }

    private static func easeInCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u * u * u
    }

    private static func easeInOutCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u < 0.5 ? 4.0 * u * u * u : 1.0 - pow(-2.0 * u + 2.0, 3.0) / 2.0
    }

    private static func easeOutBack(_ t: Double) -> Double {
        let u = clamp01(t)
        let c1 = 1.45
        let c3 = c1 + 1.0
        return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
    }

    private static func lerpCG(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(clamp01(t))
    }

    private static func lerpPoint(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}
