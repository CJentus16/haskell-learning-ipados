import CoreGraphics
import Foundation
import SwiftUI
import XCTest
@testable import HaskellLearning

final class LottieEngineTests: XCTestCase {

    // MARK: - 1. Cubic Bezier Easing Solver

    func testSolveCubicBezierEndpointsLinearityAndMonotonicity() {
        // Endpoints & out-of-range clamping
        XCTAssertEqual(LottieEvaluator.solveCubicBezier(x: -0.5, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(LottieEvaluator.solveCubicBezier(x: 0.0, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(LottieEvaluator.solveCubicBezier(x: 1.0, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0), 1.0, accuracy: 1e-9)
        XCTAssertEqual(LottieEvaluator.solveCubicBezier(x: 1.75, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0), 1.0, accuracy: 1e-9)

        // Linear identity fast path
        for step in 1..<10 {
            let x = Double(step) / 10.0
            XCTAssertEqual(
                LottieEvaluator.solveCubicBezier(x: x, x1: 0.0, y1: 0.0, x2: 1.0, y2: 1.0),
                x,
                accuracy: 1e-6
            )
            XCTAssertEqual(
                LottieEvaluator.solveCubicBezier(x: x, x1: 0.25, y1: 0.25, x2: 0.75, y2: 0.75),
                x,
                accuracy: 1e-6
            )
        }

        // Standard ease-in-out: symmetric at 0.5 and strictly increasing
        let mid = LottieEvaluator.solveCubicBezier(x: 0.5, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0)
        XCTAssertEqual(mid, 0.5, accuracy: 1e-4)

        var prev = -1.0
        for step in 0...20 {
            let x = Double(step) / 20.0
            let y = LottieEvaluator.solveCubicBezier(x: x, x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0)
            XCTAssertFalse(y.isNaN)
            XCTAssertGreaterThan(y, prev, "Ease-in-out must be strictly increasing at x=\(x)")
            prev = y
        }

        // Steep / flat tangent bisection fallback stability
        for x in [0.1, 0.25, 0.5, 0.75, 0.9] {
            let ySteep = LottieEvaluator.solveCubicBezier(x: x, x1: 0.0, y1: 1.0, x2: 1.0, y2: 0.0)
            let yFlat = LottieEvaluator.solveCubicBezier(x: x, x1: 1.0, y1: 0.0, x2: 0.0, y2: 1.0)
            XCTAssertTrue(ySteep.isFinite && ySteep >= 0.0 && ySteep <= 1.0)
            XCTAssertTrue(yFlat.isFinite && yFlat >= 0.0 && yFlat <= 1.0)
        }
    }

    // MARK: - 2. Keyframe Evaluation (Scalar, Vector, Point, Hold, Separated, Transform)

    func testScalarAndVectorKeyframeInterpolationAndHold() {
        let scalar = LottieAnimatedScalar(
            isAnimated: true,
            staticValue: 0.0,
            keyframes: [
                LottieNumericKeyframe(time: 10, startValue: [0.0], endValue: [100.0]),
                LottieNumericKeyframe(time: 30, startValue: [100.0], hold: true),
                LottieNumericKeyframe(time: 50, startValue: [200.0]),
            ]
        )

        // Clamped before first keyframe
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 0), 0.0, accuracy: 1e-6)
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 10), 0.0, accuracy: 1e-6)
        // Linear midpoint between t=10 and t=30
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 20), 50.0, accuracy: 1e-6)
        // Hold keyframe stays pinned at 100.0 across [30, 50)
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 30), 100.0, accuracy: 1e-6)
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 45), 100.0, accuracy: 1e-6)
        // Clamped at/after last keyframe
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 50), 200.0, accuracy: 1e-6)
        XCTAssertEqual(LottieEvaluator.evaluateScalar(scalar, at: 99), 200.0, accuracy: 1e-6)

        // Vector & Point interpolation
        let vec = LottieAnimatedVector(
            isAnimated: true,
            isSeparated: false,
            staticValue: [0.0, 0.0],
            keyframes: [
                LottieNumericKeyframe(time: 0, startValue: [10.0, 20.0], endValue: [50.0, 100.0]),
                LottieNumericKeyframe(time: 40, startValue: [50.0, 100.0]),
            ],
            separatedX: nil,
            separatedY: nil
        )
        let midVec = LottieEvaluator.evaluateVector(vec, at: 20)
        XCTAssertEqual(midVec.count, 2)
        XCTAssertEqual(midVec[0], 30.0, accuracy: 1e-6)
        XCTAssertEqual(midVec[1], 60.0, accuracy: 1e-6)

        let midPt = LottieEvaluator.evaluatePoint(vec, at: 20)
        XCTAssertEqual(midPt.x, 30.0, accuracy: 1e-6)
        XCTAssertEqual(midPt.y, 60.0, accuracy: 1e-6)

        // Separated X / Y dimensions
        let sepX = LottieAnimatedScalar(
            isAnimated: true,
            staticValue: 0,
            keyframes: [
                LottieNumericKeyframe(time: 0, startValue: [0]),
                LottieNumericKeyframe(time: 10, startValue: [100]),
            ]
        )
        let sepY = LottieAnimatedScalar.constant(42)
        let separated = LottieAnimatedVector(
            isAnimated: true,
            isSeparated: true,
            staticValue: [0, 42],
            keyframes: [],
            separatedX: sepX,
            separatedY: sepY
        )
        let sepPt = LottieEvaluator.evaluatePoint(separated, at: 5)
        XCTAssertEqual(sepPt.x, 50.0, accuracy: 1e-6)
        XCTAssertEqual(sepPt.y, 42.0, accuracy: 1e-6)
    }

    func testTransformMatrixComposition() {
        let transform = LottieTransform(
            opacity: .constant(100),
            rotation: .constant(90),
            position: .constant([100, 50]),
            anchorPoint: .constant([10, 20]),
            scale: .constant([200, 100])
        )
        let matrix = LottieEvaluator.evaluateTransformMatrix(transform, at: 0)
        // Applying matrix to anchor point (10, 20) must land exactly at position (100, 50)
        let transformedAnchor = CGPoint(x: 10, y: 20).applying(matrix)
        XCTAssertEqual(transformedAnchor.x, 100.0, accuracy: 1e-4)
        XCTAssertEqual(transformedAnchor.y, 50.0, accuracy: 1e-4)

        // Identity transform leaves arbitrary point unchanged
        let idMatrix = LottieEvaluator.evaluateTransformMatrix(.identity, at: 0)
        let pt = CGPoint(x: 37, y: -19).applying(idMatrix)
        XCTAssertEqual(pt.x, 37.0, accuracy: 1e-6)
        XCTAssertEqual(pt.y, -19.0, accuracy: 1e-6)
    }

    // MARK: - 3. LottieThemeAdapter Light/Dark & Alpha Invariance

    func testLottieThemeAdapterLightDarkAndAlphaInvariance() {
        let studioTokens: [(paper: [Double], expectedInk: (Double, Double, Double), label: String)] = [
            ([0.169, 0.290, 0.796, 1.0], (0.486, 0.608, 1.000), "Studio Signature Indigo"),
            ([0.086, 0.090, 0.106, 0.8], (0.925, 0.929, 0.941), "Studio Ink"),
            ([0.118, 0.353, 0.314, 0.5], (0.298, 0.796, 0.643), "Botanical Pine"),
            ([0.988, 0.984, 0.973, 0.25], (0.086, 0.098, 0.129), "Cotton Folio Surface"),
            ([0.659, 0.325, 0.157, 0.0], (0.961, 0.514, 0.420), "Terracotta Pitfall"),
        ]

        for row in studioTokens {
            let light = LottieThemeAdapter.adaptRGBA(row.paper, isDarkTheme: false)
            let dark = LottieThemeAdapter.adaptRGBA(row.paper, isDarkTheme: true)

            // Light preserves paper RGB
            XCTAssertEqual(light.r, row.paper[0], accuracy: 1e-6, row.label)
            XCTAssertEqual(light.g, row.paper[1], accuracy: 1e-6, row.label)
            XCTAssertEqual(light.b, row.paper[2], accuracy: 1e-6, row.label)

            // Dark maps to calibrated ink token
            XCTAssertEqual(dark.r, row.expectedInk.0, accuracy: 1e-3, row.label)
            XCTAssertEqual(dark.g, row.expectedInk.1, accuracy: 1e-3, row.label)
            XCTAssertEqual(dark.b, row.expectedInk.2, accuracy: 1e-3, row.label)

            // Alpha is strictly invariant between light & dark
            XCTAssertEqual(dark.a, light.a, accuracy: 1e-9, "Alpha must be invariant for \(row.label)")
            XCTAssertEqual(dark.a, row.paper[3], accuracy: 1e-9, row.label)
        }

        // Arbitrary fallback colors + 0..255 normalization + alpha invariance
        let alphas: [Double] = [0.0, 0.15, 0.5, 0.73, 1.0]
        for a in alphas {
            let lightBright = LottieThemeAdapter.adaptRGBA([0.95, 0.90, 0.85, a], isDarkTheme: false)
            let darkBright = LottieThemeAdapter.adaptRGBA([0.95, 0.90, 0.85, a], isDarkTheme: true)
            XCTAssertEqual(darkBright.a, lightBright.a, accuracy: 1e-9)
            XCTAssertLessThan(darkBright.r, lightBright.r, "Very bright fallback should darken in dark mode")

            let darkLow = LottieThemeAdapter.adaptRGBA([0.05, 0.10, 0.12, a], isDarkTheme: true)
            XCTAssertEqual(darkLow.a, a, accuracy: 1e-9)
            XCTAssertGreaterThan(darkLow.r, 0.05, "Very dark fallback should brighten in dark mode")
        }

        // 0..255 normalization
        let byteColor = LottieThemeAdapter.adaptRGBA([255.0, 0.0, 127.5, 255.0], isDarkTheme: false)
        XCTAssertEqual(byteColor.r, 1.0, accuracy: 1e-6)
        XCTAssertEqual(byteColor.g, 0.0, accuracy: 1e-6)
        XCTAssertEqual(byteColor.b, 0.5, accuracy: 1e-6)
        XCTAssertEqual(byteColor.a, 1.0, accuracy: 1e-6)
    }

    // MARK: - 4. Full Decode & Evaluation of All Bundled Resources/Lottie/*.json

    func testAllBundledLottieAssetsDecodeAndEvaluateCleanly() throws {
        let lottieURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "Lottie") ?? []
        XCTAssertGreaterThanOrEqual(lottieURLs.count, 9, "Expected all 9 bundled Lottie JSON assets")

        let expectedNames: Set<String> = [
            "chapter_complete_seal",
            "chapter_loading_lambda",
            "fold_reduction_flow",
            "functor_applicative_monad",
            "lambda_masthead_pulse",
            "lazy_thunk_sharing",
            "redex_tap_spark",
            "typeclass_constellation",
            "zipper_tree_focus",
        ]
        let discoveredNames = Set(lottieURLs.map { $0.deletingPathExtension().lastPathComponent })
        XCTAssertTrue(expectedNames.isSubset(of: discoveredNames), "Missing expected Lottie assets")

        for name in expectedNames.sorted() {
            let anim = try XCTUnwrap(
                LottieCache.shared.animation(named: name, in: .main),
                "Failed to decode bundled Lottie asset: \(name).json"
            )
            XCTAssertGreaterThan(anim.frameRate, 0, "\(name) invalid frameRate")
            XCTAssertGreaterThan(anim.width, 0, "\(name) invalid width")
            XCTAssertGreaterThan(anim.height, 0, "\(name) invalid height")
            XCTAssertGreaterThanOrEqual(anim.totalFrames, 1, "\(name) invalid totalFrames")
            XCTAssertGreaterThan(anim.duration, 0, "\(name) invalid duration")
            XCTAssertFalse(anim.layers.isEmpty, "\(name) has no layers")

            // Evaluate every renderable layer's world transform at start, mid, and end frames
            let sampleFrames = [anim.inPoint, (anim.inPoint + anim.outPoint) * 0.5, anim.outPoint]
            for frame in sampleFrames {
                for layer in anim.renderableShapeLayers {
                    var visited: Set<Int> = []
                    if let idx = layer.index { visited.insert(idx) }
                    let m = LottieEvaluator.worldTransform(
                        for: layer,
                        layersByIndex: anim.layersByIndex,
                        at: frame,
                        visited: &visited
                    )
                    XCTAssertTrue(
                        m.a.isFinite && m.b.isFinite && m.c.isFinite && m.d.isFinite && m.tx.isFinite && m.ty.isFinite,
                        "Non-finite transform in \(name) at frame \(frame)"
                    )
                }
            }
        }
    }
}
