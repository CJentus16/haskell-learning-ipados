import CoreGraphics
import SwiftUI

// MARK: - 32-Bit Translucent Frosted Ice Slab Winter Diorama Pixel Easter Egg (Native VSync)

private final class EasterEggFrozenClock: @unchecked Sendable {
    var lastElapsed: Double = 0
}

/// Translucent 3-layer frosted ice slab overlay + silky native-VSync 32-bit winter story diorama displayed
/// inside an idle `StudioSidebarSearchField`. Mounts its `TimelineView` strictly while visible
/// (0.0% idle CPU/GPU when hidden), pauses instantaneously on interrupt so the exact last frame
/// stays frozen during pure-GPU opacity dissolve, and cycles across 4 continuous 24-second diegetic
/// short films (`96.0s` full cycle: `22.2s` diegetic story + `1.8s` serene 100%-still empty-ice
/// breath; order: Ice Fishing → Bilateral Ice Hockey → Alpine Skiing → Living Snowman) over calm
/// glassy frosted ice with zero live CoreAnimation blur on `UITextField`.
struct StudioPixelSearchEasterEgg: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?

    let isDark: Bool
    let isHighContrast: Bool
    let isRunning: Bool
    let debugScene: String?
    let debugOffset: Double?

    @State private var startDate: Date = .now
    @State private var clockBox = EasterEggFrozenClock()

    init(
        isDark: Bool,
        isHighContrast: Bool,
        isRunning: Bool,
        debugScene: String?,
        debugOffset: Double?
    ) {
        self.isDark = isDark
        self.isHighContrast = isHighContrast
        self.isRunning = isRunning
        self.debugScene = debugScene
        self.debugOffset = debugOffset
    }

    private var effectiveRunning: Bool {
        isRunning && !(store?.isReaderActivelyScrolling ?? false)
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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let running = effectiveRunning
        let activeIsDark = resolvedIsDark

        ZStack {
            // Static 3-layer frosted ice slab + top-right frost dendrite + 4 hairline cracks +
            // 12 trapped air bubbles, pre-rasterized ONCE via `.drawingGroup()` (0 per-frame blur).
            StudioFrostedIceBackdrop(
                isDark: activeIsDark,
                isHighContrast: isHighContrast,
                shape: shape
            )

            TimelineView(.animation(paused: !running)) { timeline in
                let frameElapsed = resolvedElapsed(for: timeline.date, running: running)
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    PixelWinterDioramaRenderer.draw(
                        in: &context,
                        size: size,
                        elapsed: frameElapsed,
                        isDark: activeIsDark,
                        isHighContrast: isHighContrast,
                        debugScene: debugScene,
                        debugOffset: debugOffset
                    )
                }
            }
        }
        .overlay(
            // Layer 1 of 3-layer ice slab: crisp 1pt outer ice border
            // Light: #6DA9D4–#77B4DF top, #8ABBDE sides, #7FA6C2 bottom
            // Dark (墨夜): calibrated cool-slate obsidian-glacier outer rim
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: activeIsDark
                            ? [
                                .init(color: Color(hex: 0x6EAAD6).opacity(isHighContrast ? 0.96 : 0.80), location: 0.0),
                                .init(color: Color(hex: 0x558EB9).opacity(isHighContrast ? 0.92 : 0.72), location: 0.50),
                                .init(color: Color(hex: 0x3D719B).opacity(isHighContrast ? 0.95 : 0.78), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0x6DA9D4).opacity(isHighContrast ? 0.98 : 0.92), location: 0.0),
                                .init(color: Color(hex: 0x77B4DF).opacity(isHighContrast ? 0.96 : 0.89), location: 0.22),
                                .init(color: Color(hex: 0x8ABBDE).opacity(isHighContrast ? 0.95 : 0.86), location: 0.55),
                                .init(color: Color(hex: 0x7FA6C2).opacity(isHighContrast ? 0.98 : 0.92), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
        )
        .onChange(of: running) { wasRunning, nowRunning in
            // Start cleanly from 0.0 after calm frost-in settle, or resume from the exact paused
            // frame after Reader scrolling settles.
            if nowRunning && !wasRunning {
                startDate = Date().addingTimeInterval(-clockBox.lastElapsed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Static 3-layer frosted glacier ice slab with crisp inset specular highlight ring, ~5pt inner ice
/// bevel gradient, asymmetrical top-right frost dendrite/fern, 4 edge-anchored hairline pixel cracks,
/// and 12 trapped air bubbles — pre-rasterized ONCE inside `.drawingGroup()` so zero live blur runs
/// on `UITextField` or per frame.
private struct StudioFrostedIceBackdrop: View {
    let isDark: Bool
    let isHighContrast: Bool
    let shape: RoundedRectangle

    var body: some View {
        let centerAlpha: Double = isDark
            ? (isHighContrast ? 0.64 : 0.52)
            : (isHighContrast ? 0.60 : 0.50)
        let edgeAlpha: Double = isDark
            ? (isHighContrast ? 0.78 : 0.66)
            : (isHighContrast ? 0.76 : 0.66)

        ZStack {
            // 1. Translucent center glacier wash (#AEDEF7 edge -> #B6E5FA center in Light;
            //    deep translucent slate-glacier #163652 -> #0C1F32 in Dark)
            //    so the unblurred dimmed search icon & placeholder stay softly readable underneath.
            shape.fill(
                LinearGradient(
                    stops: isDark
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
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // 1b. Soft left/right cap bevel thickening (#8FC4EB -> clear)
            shape.fill(
                LinearGradient(
                    stops: isDark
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
                        ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            // 2. Asymmetrical top-right frost veil mist (keeps left & center airy and calm)
            RadialGradient(
                colors: isDark
                    ? [
                        Color(hex: 0xB4E2FF).opacity(isHighContrast ? 0.24 : 0.17),
                        Color(hex: 0x6BB5E8).opacity(0.06),
                        .clear,
                    ]
                    : [
                        Color(hex: 0xE6F6FF).opacity(isHighContrast ? 0.56 : 0.44),
                        Color(hex: 0xAEDEF7).opacity(0.18),
                        .clear,
                    ],
                center: .topTrailing,
                startRadius: 2,
                endRadius: 56
            )

            // 3. Layer 3 of 3-layer ice slab: Soft ~5pt inner ice bevel gradient
            //    (#8FC4EB -> #AEDEF7 -> translucent #B6E5FA), blurred ONCE inside `.drawingGroup()`.
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0x3A74A2).opacity(isHighContrast ? 0.72 : 0.56), location: 0.0),
                                .init(color: Color(hex: 0x245178).opacity(isHighContrast ? 0.50 : 0.36), location: 0.50),
                                .init(color: Color(hex: 0x31658F).opacity(isHighContrast ? 0.66 : 0.50), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0x8FC4EB).opacity(isHighContrast ? 0.90 : 0.78), location: 0.0),
                                .init(color: Color(hex: 0xAEDEF7).opacity(isHighContrast ? 0.70 : 0.56), location: 0.50),
                                .init(color: Color(hex: 0x8FC4EB).opacity(isHighContrast ? 0.86 : 0.74), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 5.5
                )
                .blur(radius: 2.1)
                .clipShape(shape)

            // 4. Layer 2 of 3-layer ice slab: Crisp 1pt inset bright specular highlight ring
            //    Light: #D3E8F9–#D0E5F5 top, #C5EBFF bottom
            //    Dark: icy specular slate-cyan highlight ring
            shape
                .inset(by: 1.0)
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xCBEAFF).opacity(isHighContrast ? 0.70 : 0.50), location: 0.0),
                                .init(color: Color(hex: 0x8EC7F0).opacity(isHighContrast ? 0.42 : 0.26), location: 0.50),
                                .init(color: Color(hex: 0xA8DCFF).opacity(isHighContrast ? 0.58 : 0.40), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xD3E8F9).opacity(isHighContrast ? 0.98 : 0.92), location: 0.0),
                                .init(color: Color(hex: 0xD0E5F5).opacity(isHighContrast ? 0.94 : 0.86), location: 0.26),
                                .init(color: Color(hex: 0xDCF2FF).opacity(isHighContrast ? 0.82 : 0.68), location: 0.58),
                                .init(color: Color(hex: 0xC5EBFF).opacity(isHighContrast ? 0.96 : 0.88), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )

            // 5. Static top-right frost dendrite/fern, 4 edge-anchored hairline cracks, &
            //    12 static trapped air bubbles — pre-rasterized ONCE into `.drawingGroup()`.
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                PixelWinterDioramaRenderer.drawGlassFrostAndCracks(
                    in: &context,
                    size: size,
                    isDark: isDark,
                    isHighContrast: isHighContrast
                )
            }
            .clipShape(shape)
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

    // MARK: Static Frosted Ice Details (Pre-Rasterized ONCE in StudioFrostedIceBackdrop)

    /// Renders:
    /// 1. Asymmetrical top-right frost dendrite/fern (`topRightFrostFernSprite` + delicate edge sprigs,
    ///    leaving left & center airy and clean).
    /// 2. 4 organic edge-anchored hairline pixel-stepped cracks (dark ice-blue core + 1px white highlight).
    /// 3. 12 static trapped air bubbles (`iceBubbleSeeds`, `1.0–2.4pt` white-rimmed specks).
    static func drawGlassFrostAndCracks(
        in context: inout GraphicsContext,
        size: CGSize,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        guard size.width >= 96, size.height >= 26 else { return }
        let w = size.width
        let h = size.height

        // 1. Asymmetrical top-right corner frost dendrite/fern
        let fernW = CGFloat(topRightFrostFernSprite.width) * finePx
        drawFrostSprite(
            topRightFrostFernSprite,
            in: &context,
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
        let sprigIceBlue = (isDark ? Color(hex: 0x6BB5E8) : Color(hex: 0x6BB5E8))
            .opacity(isDark ? (isHighContrast ? 0.38 : 0.26) : (isHighContrast ? 0.62 : 0.48))
        let sprigStartX = max(w * 0.68, w - fernW - 14.0)
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w - 3.0, y: 3.0),
            to: CGPoint(x: sprigStartX, y: min(h * 0.34, 13.5)),
            coreColor: sprigIceBlue,
            highlightColor: sprigHighlight,
            seed: 9
        )

        // 2. Four organic edge-anchored hairline pixel-stepped cracks (dark ice-blue core + 1px white highlight)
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

        // 3. Twelve static trapped air bubbles (1.0–2.4pt white-rimmed specks)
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
            drawContactShadow(in: &context, centerX: layout.sledParkX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48, isDark: isDark)
            drawIceReflection(sledSprite, in: &context, originX: layout.sledParkX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark)
            drawSprite(sledSprite, in: &context, originX: layout.sledParkX, originY: sledY, maxWidth: layout.width, flipX: false, isDark: isDark)
        }

        // 4. Laid Auger Beside Ice Hole (present strictly between laying down at 4.50s and picking up at 17.25s)
        if localT >= 4.50 && localT < 17.25 {
            let augW = CGFloat(augerLaidSprite.width) * px
            let augH = CGFloat(augerLaidSprite.height) * px
            let augY = layout.iceBaseY - augH
            drawContactShadow(in: &context, centerX: layout.augerRestX + augW * 0.5, baselineY: layout.iceBaseY, radiusX: augW * 0.46, isDark: isDark)
            drawIceReflection(augerLaidSprite, in: &context, originX: layout.augerRestX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark)
            drawSprite(augerLaidSprite, in: &context, originX: layout.augerRestX, originY: augY, maxWidth: layout.width, flipX: false, isDark: isDark)
        }

        // 5. Angler Choreography + Dragged Sled / Spinning Auger / Fishing Rod & 3-Beat Ballistic Catch
        if localT < 1.80 {
            // Enter from Left edge dragging loaded sled (true sub-pixel glide, ZERO alpha fade)
            let norm = clamp01(localT / 1.80)
            let u = easeOutCubic(norm)
            let speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            let pullPhase = u * 5.0
            let pullIdx = coupledStrideIndex(u: u, cycles: 5.0, frameCount: anglerPullSledFrames.count, speed: speed)
            let bob = strideMicroBob(u: norm, stridePhase: pullPhase)

            let sledW = CGFloat(woodenSledLoadedSprite.width) * px
            let sledH = CGFloat(woodenSledLoadedSprite.height) * px
            let sledX = lerpCG(-sledW - 26.0 * px, layout.sledParkX, u)
            let sledY = layout.iceBaseY - sledH
            let anglerX = sledX + sledW + 2.0 * px
            let anglerSprite = anglerPullSledFrames[pullIdx]
            let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px - bob

            // Tow rope bridging sled front runner seamlessly to built-in rope exit (col 0, rows 16–17)
            drawSteppedLine(
                in: &context,
                from: CGPoint(x: sledX + sledW - 2.0 * px, y: layout.iceBaseY - 3.5 * px),
                to: CGPoint(x: anglerX + 0.5 * px, y: anglerY + 16.5 * px),
                color: lineColor
            )
            drawContactShadow(in: &context, centerX: sledX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48, isDark: isDark)
            drawIceReflection(woodenSledLoadedSprite, in: &context, originX: sledX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark)
            drawSprite(woodenSledLoadedSprite, in: &context, originX: sledX, originY: sledY, maxWidth: layout.width, flipX: false, isDark: isDark)

            drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark)
        } else if localT < 3.10 {
            // Unload bundle from sled (1.80..2.25s) & pitch tent (2.25..3.10s)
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
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: flipX, isDark: isDark)
        } else if localT < 3.55 {
            // Walk right to drill position
            let norm = clamp01((localT - 3.10) / 0.45)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 2.5
            let walkIdx = coupledStrideIndex(u: u, cycles: 2.5, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.tentX + 16.0 * px, layout.drillStandX, u)
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark)
        } else if localT < 4.50 {
            // Auger Drill + smooth sinusoidal torso heave + circular white snow-spray ring!
            let drillPhase = localT - 3.55
            let drillU = clamp01(drillPhase / 0.95)
            let env = sin(drillU * .pi)
            let jitterX = CGFloat(sin(drillPhase * 32.0) * 0.45 * env) * px
            let torsoHeave = CGFloat((0.5 - 0.5 * cos(drillPhase * 14.0)) * 0.65 * env) * px
            let anglerSprite = anglerDrillFrames[drillTick]
            let augerSprite = augerDrillFrames[augerSpinTick]
            let augerW = CGFloat(augerSprite.width) * px
            let augerH = CGFloat(augerSprite.height) * px
            let augerX = layout.holeCenterX - augerW * 0.5 + jitterX
            let augerY = layout.iceBaseY - augerH + 1.5 * px + torsoHeave * 0.45

            drawGroundedActor(anglerSprite, in: &context, x: layout.drillStandX + jitterX, baselineY: layout.iceBaseY, hop: torsoHeave, maxWidth: layout.width, flipX: false, isDark: isDark)
            drawSprite(augerSprite, in: &context, originX: augerX, originY: augerY, maxWidth: layout.width, flipX: false, isDark: isDark)
            drawAugerSnowSprayRing(
                in: &context,
                centerX: layout.holeCenterX,
                baselineY: layout.iceBaseY - 1.0 * px,
                phase: drillPhase,
                isDark: isDark
            )
        } else if localT < 5.10 {
            // Step smoothly left from hole to casting spot after laying auger
            let norm = clamp01((localT - 4.50) / 0.60)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 3.5
            let walkIdx = coupledStrideIndex(u: u, cycles: 3.5, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.drillStandX, layout.anglerFishX, u)
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: u < 0.78, isDark: isDark)
        } else if localT < 16.60 {
            // Cast (5.10..5.65s), Calm Bobbing (5.65..8.60s), 3-Beat Ballistic Catch (8.60..12.95s), Calm Resume (12.95..16.60s)
            drawFishingActivePhase(
                in: &context,
                layout: layout,
                localT: localT,
                lineColor: lineColor,
                fishWiggleTick: fishWiggleTick,
                isDark: isDark
            )
        } else if localT < 17.30 {
            // Stow rod & walk right to pick up laid auger
            let norm = clamp01((localT - 16.60) / 0.70)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 4.0
            let walkIdx = coupledStrideIndex(u: u, cycles: 4.0, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = localT >= 17.05 ? 0 : strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerX = lerpCG(layout.anglerFishX, layout.augerRestX - 12.0 * px, u)
            let sprite = localT >= 17.05 ? anglerCrouchSprite : anglerWalkEmptyFrames[walkIdx]
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: false, isDark: isDark)
        } else if localT < 18.25 {
            // Carry auger left around tent to sled
            let norm = clamp01((localT - 17.30) / 0.95)
            let u = easeInOutCubic(norm)
            let carryPhase = u * 5.5
            let carryIdx = coupledStrideIndex(u: u, cycles: 5.5, frameCount: anglerCarryBundleFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: carryPhase)
            let anglerX = lerpCG(layout.augerRestX - 12.0 * px, layout.sledParkX + 16.0 * px, u)
            drawGroundedActor(anglerCarryBundleFrames[carryIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark)
        } else if localT < 19.65 {
            // Walk back to tent (18.25..18.60s) & collapse tent in stepped frames (18.60..19.65s)
            let norm = clamp01((localT - 18.25) / 0.35)
            let walkU = easeInOutCubic(norm)
            let walkPhase = walkU * 2.0
            let walkIdx = coupledStrideIndex(u: walkU, cycles: 2.0, frameCount: anglerWalkEmptyFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = localT < 18.60 ? strideMicroBob(u: norm, stridePhase: walkPhase) : 0
            let anglerX = lerpCG(layout.sledParkX + 16.0 * px, layout.tentX + 14.0 * px, walkU)
            let sprite = localT < 18.60 ? anglerWalkEmptyFrames[walkIdx] : anglerCrouchSprite
            let flipX = localT >= 18.60
            drawGroundedActor(sprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: flipX, isDark: isDark)
        } else if localT < 20.15 {
            // Carry rolled tent bundle left from tentX + 14*px (exact continuity!) to right of sled & load onto sled
            let norm = clamp01((localT - 19.65) / 0.50)
            let u = easeInOutCubic(norm)
            let carryPhase = u * 3.0
            let carryIdx = coupledStrideIndex(u: u, cycles: 3.0, frameCount: anglerCarryBundleFrames.count, speed: max(0.30, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: carryPhase)
            let anglerX = lerpCG(layout.tentX + 14.0 * px, layout.sledParkX + 16.0 * px, u)
            drawGroundedActor(anglerCarryBundleFrames[carryIdx], in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark)
        } else if localT < 20.70 {
            // Smooth 0.55s walk-around-sled sub-phase from right of sled to left tow position (eliminates 36pt teleport!)
            let norm = clamp01((localT - 20.15) / 0.55)
            let u = easeInOutCubic(norm)
            let walkPhase = u * 3.2
            let walkIdx = coupledStrideIndex(u: u, cycles: 3.2, frameCount: anglerWalkEmptyFrames.count, speed: max(0.35, sin(norm * .pi)))
            let bob = strideMicroBob(u: norm, stridePhase: walkPhase)
            let anglerW = CGFloat(anglerPullSledFrames[0].width) * px
            let towStartX = layout.sledParkX - anglerW - 2.0 * px
            let anglerX = lerpCG(layout.sledParkX + 16.0 * px, towStartX, u)
            let stepAroundY = layout.iceBaseY + CGFloat(sin(norm * .pi) * 1.4) * px
            drawGroundedActor(anglerWalkEmptyFrames[walkIdx], in: &context, x: anglerX, baselineY: stepAroundY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark)
        } else if localT < 22.15 {
            // Drag loaded sled smoothly off the LEFT edge cleanly clipped by rounded-rect border (ZERO alpha fade!)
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
            let sledX = anglerX + anglerW + 2.0 * px
            let sledY = layout.iceBaseY - sledH
            let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px - bob

            // Tow rope bridging mirrored rope exit (col 21, rows 16–17) seamlessly to trailing sled runner
            drawSteppedLine(
                in: &context,
                from: CGPoint(x: anglerX + anglerW - 0.5 * px, y: anglerY + 16.5 * px),
                to: CGPoint(x: sledX + 2.0 * px, y: layout.iceBaseY - 3.5 * px),
                color: lineColor
            )
            drawContactShadow(in: &context, centerX: sledX + sledW * 0.5, baselineY: layout.iceBaseY, radiusX: sledW * 0.48, isDark: isDark)
            drawIceReflection(woodenSledLoadedSprite, in: &context, originX: sledX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: true, isDark: isDark)
            drawSprite(woodenSledLoadedSprite, in: &context, originX: sledX, originY: sledY, maxWidth: layout.width, flipX: true, isDark: isDark)

            drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: bob, maxWidth: layout.width, flipX: true, isDark: isDark)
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
        if localT < 2.55 {
            tentSprite = fishingTentFlatBundleSprite
            lanternActive = false
        } else if localT < 2.85 {
            tentSprite = fishingTentHalfCollapsedSprite
            lanternActive = false
        } else if localT < 18.65 {
            tentSprite = fishingTentPitchedSprite
            lanternActive = true
        } else if localT < 19.15 {
            tentSprite = fishingTentHalfCollapsedSprite
            lanternActive = false
        } else {
            tentSprite = fishingTentFlatBundleSprite
            lanternActive = false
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

        drawContactShadow(in: &context, centerX: drawX + tw * 0.5, baselineY: layout.iceBaseY, radiusX: tw * 0.48, isDark: isDark)
        drawIceReflection(tentSprite, in: &context, originX: drawX, baselineY: layout.iceBaseY, hopHeight: 0, maxWidth: layout.width, flipX: false, isDark: isDark)
        drawSprite(tentSprite, in: &context, originX: drawX, originY: drawY, maxWidth: layout.width, flipX: false, isDark: isDark)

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

        // Smooth continuous sinusoidal rod bob synced softly to bobber motion
        let calmBob = CGFloat(sin(localT * 3.8 - 0.4) * 0.65) * px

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
            anglerSprite = (localT < 10.55) ? anglerTugHardSprite : anglerReelSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = (localT < 10.55 ? 4.0 : 2.0) * px
        } else if isBeat3 && localT < 12.50 {
            anglerSprite = anglerTugHardSprite
            rodTipOffsetX = 20.5 * px
            rodTipOffsetY = 4.0 * px
        } else {
            anglerSprite = anglerCastSprite
            rodTipOffsetX = 22.5 * px
            rodTipOffsetY = 5.5 * px + calmBob
        }

        let tugStrainX: CGFloat
        if isBeat2 && localT < 10.55 {
            let env = sin(clamp01((localT - 10.30) / 0.25) * .pi)
            tugStrainX = CGFloat((sin(localT * 28.0) * 0.7 - 0.8) * env) * px
        } else if isBeat3 && localT < 12.35 {
            let env = sin(clamp01((localT - 11.90) / 0.45) * .pi)
            tugStrainX = CGFloat((sin(localT * 28.0) * 0.7 - 0.8) * env) * px
        } else {
            tugStrainX = 0
        }
        let anglerX = layout.anglerFishX + tugStrainX
        let anglerY = layout.iceBaseY - CGFloat(anglerSprite.height) * px
        let rodTip = CGPoint(x: anglerX + rodTipOffsetX, y: anglerY + rodTipOffsetY)

        drawGroundedActor(anglerSprite, in: &context, x: anglerX, baselineY: layout.iceBaseY, hop: 0, maxWidth: layout.width, flipX: false, isDark: isDark)

        // Casting arc (5.32..5.68s)
        if localT < 5.68 {
            let castU = easeOutCubic(clamp01((localT - 5.32) / 0.36))
            let target = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY - 0.5 * px)
            let mid = lerpPoint(rodTip, target, CGFloat(castU))
            let bobberPt = CGPoint(x: mid.x, y: mid.y - parabolicArc(castU, peak: 5.5 * px))
            drawSteppedLine(in: &context, from: rodTip, to: bobberPt, color: lineColor)
            drawRedBobber(in: &context, at: bobberPt)
            return
        }

        // Beat 1 (8.60..10.15s): Silver fish parabolic gravity arc with smooth trajectory tilt + water splashes!
        if isBeat1 {
            if localT < 8.80 {
                let dip = CGFloat(1.8 + sin((localT - 8.60) * 40.0) * 1.1) * px
                let pt = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY + dip)
                drawSteppedLine(in: &context, from: rodTip, to: pt, color: lineColor)
                drawRedBobber(in: &context, at: pt)
            } else {
                let u = clamp01((localT - 8.80) / 1.30)
                let fishX = layout.holeCenterX - CGFloat(sin(u * .pi) * 6.0) * px
                let fishY = layout.holeCenterY - 1.0 * px - parabolicArc(u, peak: 15.5 * px)
                drawSteppedLine(in: &context, from: rodTip, to: CGPoint(x: fishX + 2.0 * px, y: fishY + 1.0 * px), color: lineColor)

                let fishSprite = leapingFishFrames[fishWiggleTick]
                let fx = fishX - CGFloat(fishSprite.width) * px * 0.5
                let fy = fishY - CGFloat(fishSprite.height) * px * 0.5
                let fishTilt = (u - 0.5) * 0.78
                drawSprite(fishSprite, in: &context, originX: fx, originY: fy, maxWidth: layout.width, flipX: false, isDark: isDark, rotationAngle: fishTilt)

                if u < 0.42 {
                    drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: u / 0.42, isDark: isDark)
                } else if u > 0.78 {
                    drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: (u - 0.78) / 0.22, isDark: isDark)
                }
            }
            return
        }

        // Beat 2 (10.30..11.75s): Smooth continuously rotating boot parabolic arc + water splashes + `?`
        if isBeat2 {
            let u = clamp01((localT - 10.30) / 1.38)
            let bootX = layout.holeCenterX - CGFloat(sin(u * .pi) * 9.0) * px
            let bootY = layout.holeCenterY - 1.0 * px - parabolicArc(u, peak: 14.5 * px)
            drawSteppedLine(in: &context, from: rodTip, to: CGPoint(x: bootX, y: bootY), color: lineColor)

            let bootAngle = -u * 3.5 * .pi
            let bx = bootX - CGFloat(oldBootSprite.width) * px * 0.5
            let by = bootY - CGFloat(oldBootSprite.height) * px * 0.5
            drawSprite(oldBootSprite, in: &context, originX: bx, originY: by, maxWidth: layout.width, flipX: false, isDark: isDark, rotationAngle: bootAngle)

            if u < 0.36 {
                drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: u / 0.36, isDark: isDark)
            } else if u > 0.80 {
                drawWaterSplashDroplets(in: &context, centerX: layout.holeCenterX, centerY: layout.holeCenterY, progress: (u - 0.80) / 0.20, isDark: isDark)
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

        // Beat 3 (11.90..12.95s): Short fish tug & rim splash with subtle leap tilt!
        if isBeat3 {
            let u = clamp01((localT - 11.90) / 0.95)
            let fishX = layout.holeCenterX - CGFloat(sin(u * .pi) * 2.5) * px
            let fishY = layout.holeCenterY - 1.0 * px - parabolicArc(u, peak: 6.5 * px)
            drawSteppedLine(in: &context, from: rodTip, to: CGPoint(x: fishX + 1.0 * px, y: fishY), color: lineColor)

            let fishSprite = leapingFishFrames[fishWiggleTick]
            drawSprite(
                fishSprite,
                in: &context,
                originX: fishX - CGFloat(fishSprite.width) * px * 0.5,
                originY: fishY - CGFloat(fishSprite.height) * px * 0.5,
                maxWidth: layout.width,
                flipX: false,
                isDark: isDark,
                rotationAngle: (u - 0.5) * 0.45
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

        // Calm Fishing Idle (5.68..8.60s and 12.95..16.60s)
        let bobDip = CGFloat(sin(localT * 3.8) * 0.8) * px
        let waterPt = CGPoint(x: layout.holeCenterX, y: layout.holeCenterY - 0.5 * px + bobDip)
        drawSteppedLine(in: &context, from: rodTip, to: waterPt, color: lineColor)
        drawRedBobber(in: &context, at: waterPt)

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
        let speed: Double
        let stridePhase: Double
        let flipX: Bool
        let active: Bool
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
    }

    private static func hockeyLeftCenterPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let faceOffX = width * 0.44 - spriteW * 0.5
        let baseY = iceBaseY - 2.6 * px

        if t < 0.0 || t > 20.65 {
            return HockeySkaterPose(x: -spriteW - 6.0 * px, y: baseY, hop: 0, speed: 0, stridePhase: 0, flipX: false, active: false)
        } else if t < 2.75 {
            // Wave 1 (+0.00s): Smooth curved skate inward from Left edge with realistic decel glide tail
            let norm = clamp01(t / 2.75)
            let u = easeOutCubic(norm)
            let speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(-spriteW - 6.0 * px, faceOffX, u)
            let y = baseY - CGFloat(sin(u * .pi) * 3.0) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 10.0, flipX: false, active: true)
        } else if t < 4.45 {
            // Crisp center face-off hold beat
            return HockeySkaterPose(x: faceOffX, y: baseY, hop: 0, speed: 0.05, stridePhase: 0, flipX: false, active: true)
        } else if t < 6.40 {
            // Wins face-off, stick-handles & passes to left winger
            let norm = clamp01((t - 4.45) / 1.95)
            let u = easeInOutCubic(norm)
            let speed = 0.72 * sin(norm * .pi)
            let x = lerpCG(faceOffX, width * 0.37 - spriteW * 0.5, u)
            let y = baseY + CGFloat(sin(u * .pi) * 1.4) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 9.0, flipX: t < 5.60, active: true)
        } else if t < 9.20 {
            // Tracks back toward left defensive zone
            let norm = clamp01((t - 6.40) / 2.80)
            let u = easeInOutCubic(norm)
            let speed = 0.78 * sin(norm * .pi)
            let x = lerpCG(width * 0.37 - spriteW * 0.5, width * 0.31 - spriteW * 0.5, u)
            let y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.6) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 14.0, flipX: false, active: true)
        } else if t < 12.65 {
            // Counter-attack rush across center ice for slap-shot!
            let norm = clamp01((t - 9.20) / 3.45)
            let u = easeInOutCubic(norm)
            let speed = 0.28 + 0.92 * sin(norm * .pi)
            let x = lerpCG(width * 0.31 - spriteW * 0.5, width * 0.54 - spriteW * 0.5, u)
            let y = baseY + CGFloat(sin(u * 2.0 * .pi) * 1.5) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 24.0, flipX: false, active: true)
        } else if t < 16.40 {
            // Slap-shot follow-through & clean integer-cycle celebratory victory hops!
            let norm = clamp01((t - 12.65) / 1.40)
            let u = easeOutCubic(norm)
            let speed = 0.55 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(width * 0.54 - spriteW * 0.5, width * 0.46 - spriteW * 0.5, u)
            let hop: CGFloat = (t >= 13.45 && t < 15.80)
                ? decayedIntegerHops((t - 13.45) / (15.80 - 13.45), cycles: 3.0, height: 3.6 * px)
                : 0
            return HockeySkaterPose(x: x, y: baseY, hop: hop, speed: speed, stridePhase: u * 3.2, flipX: false, active: true)
        } else if t < 17.15 {
            // Glides smoothly back toward left exit line
            let norm = clamp01((t - 16.40) / 0.75)
            let u = easeInOutCubic(norm)
            let speed = 0.48 * sin(norm * .pi)
            let x = lerpCG(width * 0.46 - spriteW * 0.5, width * 0.42 - spriteW * 0.5, u)
            return HockeySkaterPose(x: x, y: baseY, hop: 0, speed: speed, stridePhase: u * 3.2, flipX: true, active: true)
        } else {
            // Diegetic exit smoothly off LEFT edge cleanly clipped by rounded-rect border (ZERO alpha fade!)
            let norm = clamp01((t - 17.15) / 3.45)
            let u = easeInCubic(norm)
            let speed = 0.24 + 1.05 * norm * norm
            let x = lerpCG(width * 0.42 - spriteW * 0.5, -spriteW - 8.0 * px, u)
            let y = baseY + CGFloat(sin(u * .pi) * 2.4) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 12.0, flipX: true, active: true)
        }
    }

    private static func hockeyRightCenterPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let faceOffX = width * 0.56 - spriteW * 0.5
        let baseY = iceBaseY - 1.4 * px

        if t < 0.0 || t > 20.65 {
            return HockeySkaterPose(x: width + 6.0 * px, y: baseY, hop: 0, speed: 0, stridePhase: 0, flipX: true, active: false)
        } else if t < 2.75 {
            // Wave 1 (+0.00s): Symmetrical smooth curved skate inward from Right edge to center face-off
            let norm = clamp01(t / 2.75)
            let u = easeOutCubic(norm)
            let speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(width + 6.0 * px, faceOffX, u)
            let y = baseY + CGFloat(sin(u * .pi) * 2.8) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 10.0 + 3.0, flipX: true, active: true)
        } else if t < 4.45 {
            // Crisp center face-off hold beat nose-to-nose over puck
            return HockeySkaterPose(x: faceOffX, y: baseY, hop: 0, speed: 0.05, stridePhase: 0, flipX: true, active: true)
        } else if t < 7.40 {
            // Presses across center & intercepts pass
            let norm = clamp01((t - 4.45) / 2.95)
            let u = easeInOutCubic(norm)
            let speed = 0.25 + 0.72 * sin(norm * .pi)
            let x = lerpCG(faceOffX, width * 0.48 - spriteW * 0.5, u)
            let y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.8) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 14.0 + 2.0, flipX: true, active: true)
        } else if t < 9.35 {
            // Drives toward Left crease & shoots!
            let norm = clamp01((t - 7.40) / 1.95)
            let u = easeInOutCubic(norm)
            let speed = 0.28 + 0.78 * sin(norm * .pi)
            let x = lerpCG(width * 0.48 - spriteW * 0.5, width * 0.39 - spriteW * 0.5, u)
            let y = baseY + CGFloat(sin(u * .pi) * 1.4) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 12.5, flipX: true, active: true)
        } else if t < 13.45 {
            // Recovers back toward center ice
            let norm = clamp01((t - 9.35) / 4.10)
            let u = easeInOutCubic(norm)
            let speed = 0.25 + 0.75 * sin(norm * .pi)
            let x = lerpCG(width * 0.39 - spriteW * 0.5, width * 0.61 - spriteW * 0.5, u)
            let y = baseY - CGFloat(sin(u * 2.0 * .pi) * 1.5) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 20.0 + 4.0, flipX: t >= 12.60, active: true)
        } else if t < 17.15 {
            // Good-sport glide toward right exit
            let norm = clamp01((t - 13.45) / 3.70)
            let u = easeInOutCubic(norm)
            let speed = 0.34 * sin(norm * .pi)
            let x = lerpCG(width * 0.61 - spriteW * 0.5, width * 0.58 - spriteW * 0.5, u)
            return HockeySkaterPose(x: x, y: baseY, hop: 0, speed: speed, stridePhase: u * 10.0, flipX: t < 16.40, active: true)
        } else {
            // Diegetic exit smoothly off RIGHT edge cleanly clipped by rounded-rect border (ZERO alpha fade!)
            let norm = clamp01((t - 17.15) / 3.45)
            let u = easeInCubic(norm)
            let speed = 0.24 + 1.05 * norm * norm
            let x = lerpCG(width * 0.58 - spriteW * 0.5, width + 8.0 * px, u)
            let y = baseY - CGFloat(sin(u * .pi) * 2.2) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 12.0 + 3.0, flipX: false, active: true)
        }
    }

    private static func hockeyLeftWingerPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let flankX = width * 0.27 - spriteW * 0.5
        let baseY = iceBaseY - 3.6 * px

        if t < 1.53 || t > 19.65 {
            return HockeySkaterPose(x: -spriteW - 6.0 * px, y: baseY, hop: 0, speed: 0, stridePhase: 0, flipX: false, active: false)
        } else if t < 3.75 {
            // Wave 3 (+1.53s): Skates in from Left edge past goal to flank position
            let norm = clamp01((t - 1.53) / 2.22)
            let u = easeOutCubic(norm)
            let speed = 1.05 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(-spriteW - 6.0 * px, flankX, u)
            let y = baseY + CGFloat(sin(u * .pi) * 2.0) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 8.0, flipX: false, active: true)
        } else if t < 16.40 {
            // Smoothly windowed flank weave (returns cleanly to 0 at 3.75s & 16.40s — zero 6pt teleport!)
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let weaveEnv = sin(weaveU * .pi)
            let weaveAmp = min(12.0 * px, width * 0.045)
            let weave = CGFloat(sin((t - 3.75) * 1.45) * weaveEnv) * weaveAmp
            let weaveVel = abs(cos((t - 3.75) * 1.45)) * weaveEnv
            let hop: CGFloat = (t >= 13.70 && t < 15.70)
                ? decayedIntegerHops((t - 13.70) / (15.70 - 13.70), cycles: 3.0, height: 3.0 * px)
                : 0
            return HockeySkaterPose(x: flankX + weave, y: baseY, hop: hop, speed: 0.14 + 0.42 * weaveVel, stridePhase: (t - 3.75) * 6.0, flipX: false, active: true)
        } else {
            // Diegetic bilateral exit off LEFT edge cleanly clipped!
            let norm = clamp01((t - 16.40) / 3.20)
            let u = easeInCubic(norm)
            let speed = 0.24 + 0.98 * norm * norm
            let x = lerpCG(flankX, -spriteW - 8.0 * px, u)
            let y = baseY - CGFloat(sin(u * .pi) * 1.8) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 11.0, flipX: true, active: true)
        }
    }

    private static func hockeyRightWingerPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let spriteW: CGFloat = 22.0 * px
        let flankX = width * 0.73 - spriteW * 0.5
        let baseY = iceBaseY - 3.4 * px

        if t < 1.53 || t > 19.65 {
            return HockeySkaterPose(x: width + 6.0 * px, y: baseY, hop: 0, speed: 0, stridePhase: 0, flipX: true, active: false)
        } else if t < 3.75 {
            // Wave 3 (+1.53s): Skates in from Right edge past goal to flank position
            let norm = clamp01((t - 1.53) / 2.22)
            let u = easeOutCubic(norm)
            let speed = 1.05 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(width + 6.0 * px, flankX, u)
            let y = baseY - CGFloat(sin(u * .pi) * 2.0) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 8.0 + 3.0, flipX: true, active: true)
        } else if t < 16.40 {
            let weaveU = clamp01((t - 3.75) / (16.40 - 3.75))
            let weaveEnv = sin(weaveU * .pi)
            let weaveAmp = min(12.0 * px, width * 0.045)
            let weave = CGFloat(sin((t - 3.75) * 1.45 + .pi) * weaveEnv) * weaveAmp
            let weaveVel = abs(cos((t - 3.75) * 1.45 + .pi)) * weaveEnv
            return HockeySkaterPose(x: flankX + weave, y: baseY, hop: 0, speed: 0.14 + 0.42 * weaveVel, stridePhase: (t - 3.75) * 6.0 + 3.0, flipX: true, active: true)
        } else {
            // Diegetic bilateral exit off RIGHT edge cleanly clipped!
            let norm = clamp01((t - 16.40) / 3.20)
            let u = easeInCubic(norm)
            let speed = 0.24 + 0.98 * norm * norm
            let x = lerpCG(flankX, width + 8.0 * px, u)
            let y = baseY + CGFloat(sin(u * .pi) * 1.8) * px
            return HockeySkaterPose(x: x, y: y, hop: 0, speed: speed, stridePhase: u * 11.0 + 3.0, flipX: false, active: true)
        }
    }

    /// Wave 2 (+0.58s): Goalies physically push red-framed goal cages in from L & R, plant them,
    /// skate around to crouch in their creases, and at 17.50–22.05s push both nets back off L & R edges!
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
        // Pushing gloves sit at cols 17–19 (rightward) / cols 2–4 (mirrored leftward) of 22px goalie sprite
        let pushInBehindX: CGFloat = isLeft
            ? (parkedGoalX - 18.0 * px)
            : (parkedGoalX + goalW - 4.0 * px)
        let pushOutGrabX: CGFloat = isLeft
            ? (parkedGoalX + goalW - 4.0 * px)
            : (parkedGoalX - 18.0 * px)
        let offGoalX: CGFloat = isLeft ? (-goalW - 24.0 * px) : (width + 24.0 * px)
        let offGoalieX: CGFloat = isLeft ? (-goalW - goalieW - 18.0 * px) : (width + goalW + 18.0 * px)

        // Net rattle when Left center scores into Right net (13.30..14.20s)
        let rattleX: CGFloat
        if !isLeft && localT >= 13.30 && localT < 14.20 {
            let rp = (localT - 13.30) / 0.90
            rattleX = CGFloat(sin(rp * 7.0 * .pi) * pow(1.0 - rp, 1.5) * 2.2) * px
        } else {
            rattleX = 0
        }

        if localT < 0.58 || localT > 22.08 {
            return HockeyGoalieState(
                x: offGoalieX, y: goalieY, goalX: offGoalX, goalY: goalY,
                speed: 0, stridePhase: 0, flipGoalieX: !isLeft, pushing: false, crouching: false, active: false, goalActive: false
            )
        } else if localT < 2.35 {
            // Wave 2 Push-In: Goalie physically pushes goal cage from edge to crease!
            let norm = clamp01((localT - 0.58) / 1.77)
            let u = easeOutCubic(norm)
            let gx = lerpCG(offGoalX, parkedGoalX, u)
            let goalieX = isLeft ? (gx - 18.0 * px) : (gx + goalW - 4.0 * px)
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: gx, goalY: goalY,
                speed: 0.95 * (1.0 - norm) * (1.0 - norm), stridePhase: u * 5.0, flipGoalieX: !isLeft, pushing: true, crouching: false, active: true, goalActive: true
            )
        } else if localT < 3.25 {
            // Skates smoothly around front of planted net to crease position
            let norm = clamp01((localT - 2.35) / 0.90)
            let u = easeInOutCubic(norm)
            let goalieX = lerpCG(pushInBehindX, crouchX, u)
            let arcY = goalieY + CGFloat(sin(u * .pi) * 2.2) * px
            return HockeyGoalieState(
                x: goalieX, y: arcY, goalX: parkedGoalX, goalY: goalY,
                speed: 0.65 * sin(norm * .pi), stridePhase: u * 4.0, flipGoalieX: !isLeft, pushing: false, crouching: false, active: true, goalActive: true
            )
        } else if localT < 17.50 {
            // Crouched alertly in crease guarding the net; shiftY smoothly enveloped to 0 at 3.25s & 17.50s!
            let shiftEnv = clamp01((localT - 3.25) / 0.35) * clamp01((17.50 - localT) / 0.50)
            let shiftY: CGFloat = CGFloat(sin(localT * 2.6 + (isLeft ? 0 : 1.5)) * 0.45 * shiftEnv) * px
            return HockeyGoalieState(
                x: crouchX, y: goalieY + shiftY, goalX: parkedGoalX + rattleX, goalY: goalY,
                speed: 0.05, stridePhase: 0, flipGoalieX: !isLeft, pushing: false, crouching: true, active: true, goalActive: true
            )
        } else if localT < 18.10 {
            // Turns toward net frame and plants gloves flush on the goal post for pack-out
            let norm = clamp01((localT - 17.50) / 0.60)
            let u = easeInOutCubic(norm)
            let goalieX = lerpCG(crouchX, pushOutGrabX, u)
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: parkedGoalX, goalY: goalY,
                speed: 0.45 * sin(norm * .pi), stridePhase: u * 2.5, flipGoalieX: isLeft, pushing: true, crouching: false, active: true, goalActive: true
            )
        } else {
            // Diegetic Pack-Out: Goalie physically pushes goal cage smoothly back off the edge!
            let norm = clamp01((localT - 18.10) / 3.92)
            let u = easeInCubic(norm)
            let gx = lerpCG(parkedGoalX, offGoalX, u)
            let goalieX = isLeft ? (gx + goalW - 4.0 * px) : (gx - 18.0 * px)
            return HockeyGoalieState(
                x: goalieX, y: goalieY, goalX: gx, goalY: goalY,
                speed: 0.25 + 0.90 * norm * norm, stridePhase: u * 10.0, flipGoalieX: isLeft, pushing: true, crouching: false, active: true, goalActive: true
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
            // Face-off drop at center ice!
            let centerIce = CGPoint(x: w * 0.50, y: iceBaseY - 1.8 * px)
            let dropU = easeOutCubic(clamp01((localT - 2.55) / 0.30))
            puckPos = lerpPoint(lcBlade, centerIce, CGFloat(dropU))
        } else if localT < 5.35 {
            puckPos = lcBlade
        } else if localT < 6.00 {
            let u = easeOutCubic((localT - 5.35) / 0.65)
            puckPos = lerpPoint(lcBlade, lwBlade, CGFloat(u))
            puckVelX = lwBlade.x - lcBlade.x
            puckInFlight = true
            if localT < 5.65 { p1Frame = 9 }
        } else if localT < 7.20 {
            let u = easeOutCubic((localT - 6.00) / 1.20)
            puckPos = lerpPoint(lwBlade, rcBlade, CGFloat(u))
            puckVelX = rcBlade.x - lwBlade.x
            puckInFlight = u < 0.75
        } else if localT < 8.50 {
            puckPos = rcBlade
            if localT >= 8.10 { p2Frame = 8 } // Crimson wind-up!
        } else if localT < 9.10 {
            // Rising shot toward Left goalie crease!
            let u = easeOutCubic((localT - 8.50) / 0.60)
            puckPos = lerpPoint(rcBlade, leftNetFront, CGFloat(u))
            puckVelX = leftNetFront.x - rcBlade.x
            puckInFlight = true
            if localT < 8.85 { p2Frame = 9 }
        } else if localT < 9.75 {
            // Clutch goalie rebound pass out to Left center!
            let u = easeOutCubic((localT - 9.10) / 0.65)
            puckPos = lerpPoint(leftNetFront, lcBlade, CGFloat(u))
            puckVelX = lcBlade.x - leftNetFront.x
            puckInFlight = true
        } else if localT < 12.65 {
            puckPos = lcBlade
            if localT >= 12.10 { p1Frame = 8 } // Rocket slap-shot wind-up!
        } else if localT < 13.30 {
            // Glowing `λ` slap-shot into Right goal!
            let u = easeOutCubic((localT - 12.65) / 0.65)
            puckPos = lerpPoint(lcBlade, rightNetInterior, CGFloat(u))
            puckVelX = rightNetInterior.x - lcBlade.x
            puckInFlight = true
            p1Frame = 9
        } else if localT < 17.15 {
            puckPos = rightNetInterior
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
            drawIceReflection(hockeyGoalSprite, in: &ctx, originX: gx, baselineY: iceBaseY, hopHeight: 0, maxWidth: width, flipX: isLeft, isDark: isDark)
            drawSprite(hockeyGoalSprite, in: &ctx, originX: gx, originY: state.goalY, maxWidth: width, flipX: isLeft, isDark: isDark)
        }

        let drawGoalie: (inout GraphicsContext) -> Void = { ctx in
            guard state.active else { return }
            let sprite: PixelSprite = state.pushing ? pushSprite : (state.crouching ? crouchSprite : skateSprite)
            drawGroundedActor(sprite, in: &ctx, x: state.x, baselineY: state.y, hop: 0, maxWidth: width, flipX: state.flipGoalieX, isDark: isDark)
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
        let shadowScale = max(0.62, 1.0 - Double(pose.hop / px) * 0.08)

        drawContactShadow(in: &context, centerX: drawX + spriteW * 0.45, baselineY: pose.y, radiusX: 8.5 * px * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
        drawIceReflection(sprite, in: &context, originX: drawX, baselineY: pose.y, hopHeight: pose.hop, maxWidth: width, flipX: pose.flipX, isDark: isDark)

        let scarfAnchorX = pose.flipX ? (drawX + 14.0 * px) : (drawX + 8.0 * px)
        drawFlowingScarfTail(
            in: &context,
            anchorX: scarfAnchorX,
            anchorY: drawY + 9.5 * px,
            trailDir: pose.flipX ? 1.0 : -1.0,
            speed: pose.speed,
            time: localT + scarfTimeOffset,
            highlight: scarfHighlight,
            shadow: scarfShadow,
            segments: 5,
            opacity: 0.92
        )

        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: width, flipX: pose.flipX, isDark: isDark)
        if pose.hop < 0.2 * px && pose.speed > 0.38 && allowIceSpray {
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
        let speed: Double
        let flipX: Bool
        let frame: Int
        let carving: Bool
        let tumbled: Bool
        let active: Bool
    }

    private static func skierStoryPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> SkierStoryPose {
        let margin: CGFloat = 30.0 * px
        let baseY = iceBaseY - 2.0 * px
        guard t >= 0.0 && t <= 20.95 else {
            return SkierStoryPose(x: t < 0 ? -margin : width + margin, groundY: baseY, hopHeight: 0, speed: 0, flipX: false, frame: 0, carving: false, tumbled: false, active: false)
        }

        let rampX = min(max(width * 0.38, 76.0 * px), width - 114.0 * px)
        let rampLipX = rampX + CGFloat(skiRampSprite.width) * px - 10.0 * px
        let landX = min(width - 50.0 * px, rampLipX + 52.0 * px)
        let tumbleX = landX + 8.0 * px
        let runUpX = max(14.0 * px, rampX - 58.0 * px)

        if t < 3.40 {
            // Enter cleanly from Left edge carving crisp S-turns (velocity-coupled carving cadence)
            let norm = clamp01(t / 3.40)
            let u = easeOutCubic(norm)
            let speed = 1.15 * (1.0 - norm) * (1.0 - norm)
            let x = lerpCG(-margin, rampX + 4.0 * px, u)
            let gy = baseY + CGFloat(sin(u * 3.0 * .pi) * 2.2) * px
            let frame = coupledStrideIndex(u: u, cycles: 11.5, frameCount: 6, speed: speed)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: speed, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
        } else if t < 4.70 {
            // Diegetic Hockey-Stop Carve piling up the snow jump ramp in 3 stepped stages!
            let norm = clamp01((t - 3.40) / 1.30)
            let u = easeOutCubic(norm)
            let x = lerpCG(rampX + 4.0 * px, rampX + 12.0 * px, u)
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, speed: 0.65 * (1.0 - u), flipX: false, frame: 10, carving: u < 0.75, tumbled: false, active: true)
        } else if t < 6.00 {
            // Glides smoothly left to take a run-up
            let norm = clamp01((t - 4.70) / 1.30)
            let u = easeInOutCubic(norm)
            let speed = 0.25 + 0.75 * sin(norm * .pi)
            let x = lerpCG(rampX + 12.0 * px, runUpX, u)
            let gy = baseY - CGFloat(sin(u * .pi) * 1.4) * px
            let frame = coupledStrideIndex(u: u, cycles: 6.5, frameCount: 6, speed: speed)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: speed, flipX: u < 0.88, frame: frame, carving: true, tumbled: false, active: true)
        } else if t < 7.35 {
            // Aerodynamic speed tuck approaching ramp
            let norm = clamp01((t - 6.00) / 1.35)
            let u = easeInOutCubic(norm)
            let speed = 0.45 + 0.85 * sin(norm * .pi)
            let x = lerpCG(runUpX, rampX - 4.0 * px, u)
            let tuckFrame = 6 + (Int(floor(u * 8.0)) % 2)
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, speed: speed, flipX: false, frame: tuckFrame, carving: true, tumbled: false, active: true)
        } else if t < 8.10 {
            // Climbing smoothly up the curved snow ramp lip
            let u = clamp01((t - 7.35) / 0.75)
            let x = lerpCG(rampX - 4.0 * px, rampLipX, u)
            let lift = CGFloat(pow(u, 1.2) * 8.5) * px
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: lift, speed: 1.25, flipX: false, frame: 6, carving: false, tumbled: false, active: true)
        } else if t < 10.30 {
            // Unclamped pure smooth gravity parabola mid-air grab spin!
            let u = clamp01((t - 8.10) / 2.20)
            let x = lerpCG(rampLipX, landX, u)
            let startLift: CGFloat = 8.5 * px
            let lift = startLift * CGFloat(1.0 - u) + parabolicArc(u, peak: 8.5 * px)
            let isGrab = u >= 0.20 && u <= 0.78
            let isSpinFlip = u >= 0.38 && u <= 0.58
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: lift, speed: 1.35, flipX: isSpinFlip, frame: isGrab ? 9 : 8, carving: false, tumbled: false, active: true)
        } else if t < 10.95 {
            // Landing squash -> comic snow tumble
            let u = easeOutCubic((t - 10.30) / 0.65)
            let x = lerpCG(landX, tumbleX, u)
            let isSquash = u < 0.28
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, speed: isSquash ? 0.55 : 0.08, flipX: false, frame: isSquash ? 10 : 11, carving: false, tumbled: !isSquash, active: true)
        } else if t < 12.50 {
            // Comic dizzy pause (`?` + orbiting gold stars)
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: 0, speed: 0.04, flipX: false, frame: 11, carving: false, tumbled: true, active: true)
        } else if t < 13.60 {
            // Energetic snow shake-off (smoothly enveloped at endpoints)
            let norm = clamp01((t - 12.50) / 1.10)
            let shake = CGFloat(sin(norm * .pi) * sin((t - 12.50) * 30.0) * 1.2) * px
            return SkierStoryPose(x: tumbleX + shake, groundY: baseY, hopHeight: 0, speed: 0.28, flipX: false, frame: 12, carving: false, tumbled: false, active: true)
        } else if t < 14.70 {
            // Spring hop back onto skis (`!` emote)
            let u = clamp01((t - 13.60) / 1.10)
            let springHop: CGFloat
            let frame: Int
            if u < 0.16 {
                springHop = 0
                frame = 10
            } else if u < 0.62 {
                springHop = parabolicArc((u - 0.16) / 0.46, peak: 5.8 * px)
                frame = 8
            } else {
                springHop = 0
                frame = 0
            }
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: springHop, speed: 0.35, flipX: false, frame: frame, carving: false, tumbled: false, active: true)
        } else if t < 16.30 {
            // Glides left behind kicker to sweep it clear on the finale run!
            let norm = clamp01((t - 14.70) / 1.60)
            let u = easeInOutCubic(norm)
            let speed = 0.26 + 0.78 * sin(norm * .pi)
            let x = lerpCG(tumbleX, max(12.0 * px, rampX - 30.0 * px), u)
            let gy = baseY + CGFloat(sin(u * .pi) * 2.0) * px
            let frame = coupledStrideIndex(u: u, cycles: 8.0, frameCount: 6, speed: speed)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: speed, flipX: u < 0.88, frame: frame, carving: true, tumbled: false, active: true)
        } else {
            // Celebratory finale carve sweeping through & scattering the snow kicker into powder, waving cleanly off RIGHT edge!
            let norm = clamp01((t - 16.30) / 4.60)
            let u = easeInCubic(norm)
            let speed = 0.30 + 1.10 * norm * norm
            let x = lerpCG(max(12.0 * px, rampX - 30.0 * px), width + margin, u)
            let gy = baseY + CGFloat(sin(u * 3.5 * .pi) * 2.2) * px
            let isWaving = t >= 17.80 && t <= 19.70
            let frame = isWaving ? 13 : coupledStrideIndex(u: u, cycles: 16.0, frameCount: 6, speed: speed)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: speed, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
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

        let shadowScale = max(0.48, 1.0 - Double(pose.hopHeight / px) * 0.042)
        drawContactShadow(in: &context, centerX: drawX + spriteW * 0.5, baselineY: pose.groundY, radiusX: 10.5 * px * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
        drawIceReflection(sprite, in: &context, originX: drawX, baselineY: pose.groundY, hopHeight: pose.hopHeight, maxWidth: w, flipX: pose.flipX, isDark: isDark)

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
            drawFlowingScarfTail(in: &context, anchorX: scarfX, anchorY: scarfY, trailDir: pose.flipX ? 1.0 : -1.0, speed: pose.speed, time: localT, highlight: Color(hex: 0xDF898F), shadow: Color(hex: 0xE0B865), segments: 5, opacity: 0.92)
        }
        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: pose.flipX, isDark: isDark)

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

        // 2. Living Snowman (built in place 4.80..11.80s, awakens 11.80..16.70s, then HOPS OFF RIGHT EDGE WITH TRAVELER 16.70..21.85s — ZERO alpha fade!)
        if localT >= 4.80 && localT < 21.85 {
            let sSprite: PixelSprite
            var smOriginX = layout.snowmanOriginX
            var smBounceY: CGFloat = 0
            var smAlive = false
            var smScarfSpeed = 0.45

            if localT < 7.40 {
                sSprite = snowmanStage1Base
            } else if localT < 9.40 {
                sSprite = snowmanStage2Torso
            } else if localT < 10.65 {
                sSprite = snowmanStage3Bare
            } else if localT < 11.80 {
                sSprite = snowmanStage4HatCarrot
            } else if localT < 15.20 {
                smAlive = true
                let mt = localT - 11.80
                let seq = [1, 0, 2, 3, 4, 1, 2, 3, 0, 4]
                let idx = seq[Int(floor(mt * 4.5)) % seq.count]
                sSprite = snowmanAliveFrames[idx]
                if idx == 2 {
                    smBounceY = CGFloat(abs(sin(mt * 4.5 * .pi)) * 2.6) * px
                }
            } else if localT < 16.70 {
                smAlive = true
                let waveTick = Int(floor((localT - 15.20) * 4.0)) % 2
                sSprite = snowmanAliveFrames[waveTick == 0 ? 5 : 0]
            } else {
                // Diegetic Companion Exit: Living Snowman hops merrily right off the edge alongside Traveler!
                smAlive = true
                let u = easeInCubic(clamp01((localT - 16.70) / 5.05))
                smOriginX = lerpCG(layout.snowmanOriginX, w + layout.margin, u)
                smBounceY = CGFloat(dampedHop((localT - 16.70) / 0.58, height: 3.4)) * px
                let hopIdx = smBounceY > 1.2 * px ? 2 : 0
                sSprite = snowmanAliveFrames[hopIdx]
                smScarfSpeed = 0.55 + 0.85 * u
            }

            let shadowScale = max(0.65, 1.0 - Double(smBounceY / px) * 0.08)
            drawContactShadow(in: &context, centerX: smOriginX + snowmanW * 0.5, baselineY: iceBaseY, radiusX: 8.5 * px * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sSprite, in: &context, originX: smOriginX, baselineY: iceBaseY, hopHeight: smBounceY, maxWidth: w, flipX: false, isDark: isDark)
            if smAlive {
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: smOriginX + (localT >= 16.70 ? 6.0 : 12.5) * px,
                    anchorY: layout.snowmanOriginY - smBounceY + 10.0 * px,
                    trailDir: localT >= 16.70 ? -1.0 : 1.0,
                    speed: smScarfSpeed,
                    time: localT,
                    highlight: Color(hex: 0xDF898F),
                    shadow: Color(hex: 0xBE5E68),
                    segments: 4,
                    opacity: 0.92
                )
            }
            drawSprite(sSprite, in: &context, originX: smOriginX, originY: layout.snowmanOriginY - smBounceY, maxWidth: w, flipX: false, isDark: isDark)
        }

        // 3. Traveler Building & Departing Alongside Living Snowman (velocity-coupled strides + micro-bob)
        var travX: CGFloat = layout.buildStandX
        var travHop: CGFloat = 0
        var travSpeed: Double = 0.2
        var travFlipX = false
        var travSprite: PixelSprite = travelerWalkFrames[0]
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

            let ballSprite: PixelSprite = localT < 1.60 ? snowballSmallSprite : (localT < 3.20 ? snowballMediumSprite : snowballLargeSprite)
            let bw = CGFloat(ballSprite.width) * px
            let bh = CGFloat(ballSprite.height) * px
            let rollBob = CGFloat(abs(sin(p * 12.0 * .pi)) * 0.7 * sin(norm * .pi)) * px
            let bx = travX + 17.5 * px
            let by = iceBaseY - bh - rollBob
            drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.44, isDark: isDark)
            drawIceReflection(ballSprite, in: &context, originX: bx, baselineY: iceBaseY, hopHeight: rollBob, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(ballSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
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
                let bw = CGFloat(snowballMediumSprite.width) * px
                let bh = CGFloat(snowballMediumSprite.height) * px
                let bx = travX + 17.5 * px
                drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.44, isDark: isDark)
                drawSprite(snowballMediumSprite, in: &context, originX: bx, originY: iceBaseY - bh, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 6.70) / 0.70)
                travX = layout.buildStandX
                travSprite = u < 0.16 ? travelerCrouchSprite : travelerLiftSprite
                let pt = lerpPoint(CGPoint(x: layout.buildStandX + 17.5 * px, y: iceBaseY - 11.0 * px), CGPoint(x: layout.snowmanCenterX - 5.5 * px, y: iceBaseY - 16.0 * px), CGFloat(u))
                drawSprite(snowballMediumSprite, in: &context, originX: pt.x, originY: pt.y - parabolicArc(u, peak: 4.5 * px), maxWidth: w, flipX: false, isDark: isDark)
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
            } else if localT < 8.75 {
                let norm = clamp01((localT - 8.10) / 0.65)
                let u = easeInOutCubic(norm)
                let pushPhase = u * 2.8
                let pushIdx = coupledStrideIndex(u: u, cycles: 2.8, frameCount: travelerPushFrames.count, speed: max(0.30, sin(norm * .pi)))
                travX = lerpCG(layout.buildStandX - 11.0 * px, layout.buildStandX + 1.0 * px, u)
                travHop = strideMicroBob(u: norm, stridePhase: pushPhase)
                travSprite = travelerPushFrames[pushIdx]
                travSpeed = 0.55 * sin(norm * .pi)
                drawSprite(snowballSmallSprite, in: &context, originX: travX + 17.5 * px, originY: iceBaseY - CGFloat(snowballSmallSprite.height) * px, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 8.75) / 0.65)
                travX = layout.buildStandX + 1.0 * px
                travHop = parabolicArc(u, peak: 2.5 * px)
                travSprite = u < 0.16 ? travelerCrouchSprite : travelerLiftSprite
                let pt = lerpPoint(CGPoint(x: travX + 16.5 * px, y: iceBaseY - 11.0 * px), CGPoint(x: layout.snowmanCenterX - 4.0 * px, y: iceBaseY - 19.0 * px), CGFloat(u))
                drawSprite(snowballSmallSprite, in: &context, originX: pt.x, originY: pt.y - parabolicArc(u, peak: 4.0 * px), maxWidth: w, flipX: false, isDark: isDark)
            }
        } else if localT < 11.80 {
            // Smooth easeInOutCubic step from +1.0*px to +2.5*px (eliminates +1.5pt teleport at t=9.40s!)
            let stepU = easeInOutCubic(clamp01((localT - 9.40) / 0.45))
            travX = lerpCG(layout.buildStandX + 1.0 * px, layout.buildStandX + 2.5 * px, stepU)
            travSprite = (localT >= 9.95 && localT < 11.75) ? travelerLiftSprite : travelerWalkFrames[0]
            if localT >= 9.95 && localT < 10.65 {
                travHop = parabolicArc((localT - 9.95) / 0.70, peak: 2.2 * px)
            }
            if localT >= 10.85 && localT < 11.78 {
                let sw = easeInOutCubic((localT - 10.85) / 0.93)
                let sx = lerpCG(travX + 15.0 * px, layout.snowmanOriginX + 5.5 * px, sw)
                let sy = layout.snowmanOriginY + 9.5 * px
                fillFinePixel(in: &context, x: sx, y: sy, width: 7.0 * px, height: 2.0 * px, color: Color(hex: 0xDF898F))
                fillFinePixel(in: &context, x: sx + 1.0 * px, y: sy + 1.5 * px, width: 5.0 * px, height: 1.0 * px, color: Color(hex: 0x8A3E4A))
            }
        } else if localT < 15.20 {
            // Exact 4 integer celebratory hop cycles landing cleanly at 0.0 at t=15.20s!
            let u = easeOutCubic(min(1.0, (localT - 11.80) / 0.65))
            travX = lerpCG(layout.buildStandX + 2.5 * px, layout.buildStandX - 9.0 * px, u)
            travSprite = travelerJumpSprite
            travHop = decayedIntegerHops((localT - 11.80) / (15.20 - 11.80), cycles: 4.0, height: 4.0 * px)
            travSpeed = 0.50 * (1.0 - 0.6 * clamp01((localT - 11.80) / 3.40))
        } else if localT < 16.70 {
            travX = layout.buildStandX - 9.0 * px
            let wTick = Int(floor((localT - 15.20) * 6.5)) % max(1, travelerWaveFrames.count)
            travSprite = travelerWaveFrames[wTick]
            travSpeed = 0.15
        } else if localT < 21.55 {
            // Traveler strolls off RIGHT edge right beside the hopping living snowman!
            let norm = clamp01((localT - 16.70) / 4.75)
            let u = easeInCubic(norm)
            let speed = 0.28 + 0.95 * norm * norm
            let walkPhase = u * 13.0
            let walkIdx = coupledStrideIndex(u: u, cycles: 13.0, frameCount: travelerWalkFrames.count, speed: speed)
            travX = lerpCG(layout.buildStandX - 9.0 * px, w + layout.margin + 12.0 * px, u)
            travHop = strideMicroBob(u: norm, stridePhase: walkPhase)
            travSprite = travelerWalkFrames[walkIdx]
            travSpeed = speed
        } else {
            travActive = false
        }

        if travActive {
            let travY = iceBaseY - layout.travH - travHop
            let shadowScale = max(0.62, 1.0 - Double(travHop / px) * 0.08)
            drawContactShadow(in: &context, centerX: travX + 9.5 * px, baselineY: iceBaseY, radiusX: 8.0 * px * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(travSprite, in: &context, originX: travX, baselineY: iceBaseY, hopHeight: travHop, maxWidth: w, flipX: travFlipX, isDark: isDark)

            if localT < 10.85 {
                let scarfX = travFlipX ? (travX + 12.5 * px) : (travX + 7.5 * px)
                drawFlowingScarfTail(in: &context, anchorX: scarfX, anchorY: travY + 10.5 * px, trailDir: travFlipX ? 1.0 : -1.0, speed: travSpeed, time: localT, highlight: Color(hex: 0xDF898F), shadow: Color(hex: 0xBE5E68), segments: 4, opacity: 0.92)
            }
            drawSprite(travSprite, in: &context, originX: travX, originY: travY, maxWidth: w, flipX: travFlipX, isDark: isDark)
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

    // MARK: Shared Grounding, Warm Lantern Spill, Reflections & Pixel Primitives

    private static func drawGroundedActor(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        x: CGFloat,
        baselineY: CGFloat,
        hop: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool
    ) {
        let w = CGFloat(sprite.width) * px
        let h = CGFloat(sprite.height) * px
        let drawY = baselineY - h - hop
        let shadowScale = max(0.62, 1.0 - Double(hop / px) * 0.08)

        drawContactShadow(in: &context, centerX: x + w * 0.45, baselineY: baselineY, radiusX: 8.5 * px * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
        drawIceReflection(sprite, in: &context, originX: x, baselineY: baselineY, hopHeight: hop, maxWidth: maxWidth, flipX: flipX, isDark: isDark)
        drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: maxWidth, flipX: flipX, isDark: isDark)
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
        opacity: Double = 1.0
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
        if flipX {
            ctx.translateBy(x: originX + drawW, y: refY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: refH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: refY, width: drawW, height: refH))
        }
    }

    /// Native-VSync independent secondary scarf & ribbon physics (sub-pixel floating-point).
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
        opacity: Double
    ) {
        guard opacity > 0.02 else { return }
        let clampedSpeed = min(max(speed, 0.0), 1.4)
        let freq = 7.2 + clampedSpeed * 4.8
        let stretch = (1.15 + clampedSpeed * 0.55) * Double(px)
        let droopPerSeg = max(0.12, 0.55 - clampedSpeed * 0.32) * Double(px)

        for i in 0..<segments {
            let idx = Double(i)
            let wave = sin(time * freq - idx * 0.88) * (0.55 + clampedSpeed * 0.55) * Double(px)
            let sx = anchorX + trailDir * CGFloat(idx * stretch + 0.8 * Double(px))
            let sy = anchorY + CGFloat(wave + idx * droopPerSeg)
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

    /// Smooth sub-pixel thin line for animated tow ropes and fishing lines (zero quantization pop).
    private static func drawSteppedLine(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color
    ) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        context.stroke(path, with: .color(color), lineWidth: animPx)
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
        rotationAngle: Double = 0.0
    ) {
        let recessedAlpha: Double = isDark ? 0.94 : 0.90
        let effectiveOpacity = opacity * recessedAlpha
        guard effectiveOpacity > 0.01 else { return }
        let drawW = CGFloat(sprite.width) * scale
        let drawH = CGFloat(sprite.height) * scale
        let pad: CGFloat = abs(rotationAngle) > 0.0001 ? max(drawW, drawH) * 0.5 : 0
        if originX + drawW + pad < 0 || originX - pad > maxWidth { return }
        guard let cgImage = sprite.cachedImage(forPalette: isDark) else { return }

        var ctx = context
        ctx.opacity *= effectiveOpacity
        let image = Image(decorative: cgImage, scale: 2.0).interpolation(.low)
        if abs(rotationAngle) > 0.0001 {
            let cx = originX + drawW * 0.5
            let cy = originY + drawH * 0.5
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: .radians(rotationAngle))
            if flipX {
                ctx.scaleBy(x: -1, y: 1)
            }
            ctx.draw(image, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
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

    /// Exact constant-gravity parabolic arc peaking at `peak` when `u == 0.5`.
    private static func parabolicArc(_ u: Double, peak: CGFloat) -> CGFloat {
        let c = clamp01(u)
        return 4.0 * peak * CGFloat(c * (1.0 - c))
    }

    /// Continuous velocity-coupled sinusoidal stride micro-bob windowed to `0` at segment endpoints.
    private static func strideMicroBob(u: Double, stridePhase: Double) -> CGFloat {
        let env = sin(clamp01(u) * .pi)
        return CGFloat(env * abs(sin(stridePhase * .pi)) * 0.35) * px
    }

    /// Velocity-coupled stride frame index from monotonic eased segment progress `u` (`0...1`).
    private static func coupledStrideIndex(u: Double, cycles: Double, frameCount: Int, speed: Double) -> Int {
        guard frameCount > 1, speed >= 0.22 else { return 0 }
        let idx = Int(floor(max(0.0, u) * cycles)) % frameCount
        return idx < 0 ? idx + frameCount : idx
    }

    /// Exact integer hop cycles with decaying amplitude so every celebratory hop lands cleanly at `0.0`.
    private static func decayedIntegerHops(_ u: Double, cycles: Double, height: CGFloat) -> CGFloat {
        let c = clamp01(u)
        let phase = (c * cycles).truncatingRemainder(dividingBy: 1.0)
        let arc = 4.0 * phase * (1.0 - phase)
        let decay = pow(1.0 - c, 0.7)
        return CGFloat(arc * decay) * height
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

    /// Smooth parabolic hop with soft deceleration near apex.
    private static func dampedHop(_ cyclePhase: Double, height: Double) -> Double {
        let frac = cyclePhase.truncatingRemainder(dividingBy: 1.0)
        let u = frac < 0 ? frac + 1.0 : frac
        return 4.0 * u * (1.0 - u) * height
    }

    private static func lerpCG(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(clamp01(t))
    }

    private static func lerpPoint(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}
