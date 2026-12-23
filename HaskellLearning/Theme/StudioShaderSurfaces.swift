import SwiftUI
import UIKit

// MARK: - Statically Cached Opaque 128x128 Paper Grain Tile & Architectural Shader Surfaces

/// Generates and caches deterministic, seamlessly tileable **100% OPAQUE** (`noneSkipLast`,
/// zero alpha channel) 128×128 cotton-rag paper-grain RGB textures pre-composited onto the exact
/// `EditorialRasterColors.canvas` colors (`#FAF9F6` Light / `#0B0D12` Dark).
/// Rendering a single opaque tiled `UIImage` (`opacity = 1.0`, zero full-screen alpha blending,
/// zero live 3.71M-pixel Metal `.colorEffect` shader) minimizes PowerVR TBDR bandwidth on A10X 120Hz.
private enum StudioPaperGrainTileCache {
    private static let tilePixels: Int = 128

    static let opaqueLightCanvasTile: UIImage = makeOpaqueCanvasGrainTile(
        baseColor: EditorialRasterColors.resolve(isDark: false, isHighContrast: false).canvas,
        amplitude: 2.4
    )
    static let opaqueDarkCanvasTile: UIImage = makeOpaqueCanvasGrainTile(
        baseColor: EditorialRasterColors.resolve(isDark: true, isHighContrast: false).canvas,
        amplitude: 2.4
    )

    static func opaqueCanvasTile(isDark: Bool) -> UIImage {
        isDark ? opaqueDarkCanvasTile : opaqueLightCanvasTile
    }

    private static func hash2D(_ x: Int, _ y: Int, seed: UInt32) -> Float {
        var h = UInt32(bitPattern: Int32(x & 127)) &* 374761393
        h = h &+ UInt32(bitPattern: Int32(y & 127)) &* 668265263
        h = h ^ (seed &* 2246822519)
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0x00FF_FFFF) / Float(0x0100_0000)
    }

    private static func periodicValueNoise(
        x: Int,
        y: Int,
        periodX: Int,
        periodY: Int,
        seed: UInt32
    ) -> Float {
        let fx = Float(x) * Float(periodX) / Float(tilePixels)
        let fy = Float(y) * Float(periodY) / Float(tilePixels)
        let ix = Int(floorf(fx))
        let iy = Int(floorf(fy))
        let tx = fx - Float(ix)
        let ty = fy - Float(iy)
        let ux = tx * tx * (3.0 - 2.0 * tx)
        let uy = ty * ty * (3.0 - 2.0 * ty)

        let x0 = ((ix % periodX) + periodX) % periodX
        let x1 = (x0 + 1) % periodX
        let y0 = ((iy % periodY) + periodY) % periodY
        let y1 = (y0 + 1) % periodY

        let a = hash2D(x0, y0, seed: seed)
        let b = hash2D(x1, y0, seed: seed)
        let c = hash2D(x0, y1, seed: seed)
        let d = hash2D(x1, y1, seed: seed)

        let top = a + (b - a) * ux
        let bottom = c + (d - c) * ux
        return top + (bottom - top) * uy
    }

    private static func clampByte(_ value: Float) -> UInt8 {
        UInt8(max(0.0, min(255.0, value.rounded())))
    }

    private static func makeOpaqueCanvasGrainTile(
        baseColor: UIColor,
        amplitude: Float
    ) -> UIImage {
        var rComp: CGFloat = 0
        var gComp: CGFloat = 0
        var bComp: CGFloat = 0
        var aComp: CGFloat = 1
        baseColor.getRed(&rComp, green: &gComp, blue: &bComp, alpha: &aComp)

        let width = tilePixels
        let height = tilePixels
        let bytesPerRow = width * 4
        var rgbx = [UInt8](repeating: 255, count: width * height * 4)

        let r0 = Float(rComp * 255.0)
        let g0 = Float(gComp * 255.0)
        let b0 = Float(bComp * 255.0)

        for y in 0..<height {
            for x in 0..<width {
                let fineTooth = hash2D(x, y, seed: 11) - 0.5
                let softFiber = periodicValueNoise(x: x, y: y, periodX: 16, periodY: 16, seed: 29) - 0.5
                let directionalWeave = periodicValueNoise(x: x, y: y, periodX: 8, periodY: 32, seed: 53) - 0.5

                let delta = (fineTooth * 0.50 + softFiber * 0.35 + directionalWeave * 0.15) * (amplitude * 2.0)
                let offset = y * bytesPerRow + x * 4
                rgbx[offset] = clampByte(r0 + delta)
                rgbx[offset + 1] = clampByte(g0 + delta)
                rgbx[offset + 2] = clampByte(b0 + delta)
                rgbx[offset + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        let cgImage: CGImage? = rgbx.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let ctx = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return nil
            }
            return ctx.makeImage()
        }

        guard let cgImage else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage, scale: 2.0, orientation: .up)
    }
}

/// Single-layer opaque tactile paper / obsidian micro-grain backdrop using a statically cached
/// 128×128 opaque RGB `UIImage` tile pre-composited onto `palette.canvas` (zero alpha blending,
/// zero per-frame full-screen Metal shader overhead on A10X 120Hz displays).
public struct StudioCanvasBackdrop: View {
    @Environment(\.editorialPalette) private var palette

    public var baseColor: Color?
    public var grainIntensity: Float?

    public init(baseColor: Color? = nil, grainIntensity: Float? = nil) {
        self.baseColor = baseColor
        self.grainIntensity = grainIntensity
    }

    private var usesOpaqueDefaultTile: Bool {
        guard baseColor == nil, !palette.isHighContrast else { return false }
        if let grainIntensity {
            return grainIntensity > 0.0005
        }
        return true
    }

    public var body: some View {
        Group {
            if usesOpaqueDefaultTile {
                Image(uiImage: StudioPaperGrainTileCache.opaqueCanvasTile(isDark: palette.isDark))
                    .resizable(resizingMode: .tile)
            } else {
                (baseColor ?? palette.canvas)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Clean flat directional architectural wash modifier backed by `architecturalField` in `StudioShaders.metal`.
/// Strictly ring-free: zero concentric circles, zero radial spotlights, zero idle timers.
private struct ArchitecturalFieldModifier: ViewModifier {
    let accent: StudioRGBA
    let secondary: StudioRGBA
    let isDark: Bool

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.visualEffect { effectContent, proxy in
                effectContent.colorEffect(
                    ShaderLibrary.default.architecturalField(
                        .float2(Float(max(proxy.size.width, 1)), Float(max(proxy.size.height, 1))),
                        .float4(accent.r, accent.g, accent.b, accent.a),
                        .float4(secondary.r, secondary.g, secondary.b, secondary.a),
                        .float(isDark ? 1.0 : 0.0)
                    )
                )
            }
        } else {
            content
        }
    }
}

/// Ultra-subtle architectural studio backdrop backed by `architecturalField` in `StudioShaders.metal`.
/// Zero concentric circles, zero target bullseyes, zero idle timers.
public struct ArchitecturalShaderSurface: View {
    @Environment(\.editorialPalette) private var palette

    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?

    public init(
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil
    ) {
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
    }

    public var body: some View {
        let accent = accentColor?.studioRGBA ?? palette.accentRGBA
        let secondary = secondaryColor?.studioRGBA ?? palette.jadeRGBA

        (baseColor ?? palette.canvas)
            .modifier(
                ArchitecturalFieldModifier(
                    accent: accent,
                    secondary: secondary,
                    isDark: palette.isDark
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Backwards-compatible studio surface delegating strictly to the clean, ring-free `ArchitecturalShaderSurface`.
public struct ConstellationShaderSurface: View {
    public let focus: CGPoint
    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?
    public let phase: Double

    public init(
        focus: CGPoint = CGPoint(x: 0.5, y: 0.45),
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil,
        phase: Double = 0.0
    ) {
        self.focus = focus
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
        self.phase = phase
    }

    public var body: some View {
        ArchitecturalShaderSurface(
            accentColor: accentColor,
            secondaryColor: secondaryColor,
            baseColor: baseColor
        )
    }
}

// MARK: - Dark-Mode Top Inner Specular Highlight

private struct StudioAdaptiveTopHighlightModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let cornerRadius: CGFloat
    let highlightColor: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        // Strict zero-cost no-op in adaptive Light mode (cardTopHighlight is clear in Light mode;
        // avoids allocating unnecessary LinearGradient-stroked RoundedRectangle masks on A10X).
        if colorScheme == .dark {
            content.overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: highlightColor, location: 0.0),
                                .init(color: highlightColor.opacity(0.32), location: 0.14),
                                .init(color: .clear, location: 0.36)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            )
        } else {
            content
        }
    }
}

public extension View {
    /// Renders a single crisp `0.5pt` top-edge inner specular hairline strictly in Dark Mode
    /// to separate elevated surfaces cleanly from the obsidian canvas; zero-cost no-op in Light Mode
    /// (both concrete `.light` and adaptive Light mode).
    @ViewBuilder
    func studioTopHighlight(cornerRadius: CGFloat = StudioRadius.md, palette: EditorialPalette) -> some View {
        if !palette.isAdaptive && !palette.isDark {
            self
        } else if palette.isAdaptive {
            self.modifier(
                StudioAdaptiveTopHighlightModifier(
                    cornerRadius: cornerRadius,
                    highlightColor: palette.cardTopHighlight
                )
            )
        } else {
            self.overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: palette.cardTopHighlight, location: 0.0),
                                .init(color: palette.cardTopHighlight.opacity(0.32), location: 0.14),
                                .init(color: .clear, location: 0.36)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            )
        }
    }
}
