import AVFoundation
import Foundation
import XCTest
@testable import HaskellLearning

final class StrudelSongDSPTests: XCTestCase {

    // MARK: - 1. 60s Stability Test (44.1kHz & 48kHz across all 6 templates + all transforms)

    func testSixtySecondStabilityAt44_1kHzAnd48kHzAcrossTemplatesAndTransforms() {
        let sampleRates: [Double] = [44_100.0, 48_000.0]
        let allTransforms = StudioSongTransform.allCases
        let durationSeconds = 60
        let chunkFrames = 512

        var left = [Float](repeating: 0, count: chunkFrames)
        var right = [Float](repeating: 0, count: chunkFrames)

        // Verify all 6 templates with all 5 transforms at both 44.1kHz and 48kHz,
        // plus default preludeDMinor without transforms at 48kHz.
        var cases: [(starter: StudioSongStarter, transforms: [StudioSongTransform], rate: Double)] = []
        for rate in sampleRates {
            for starter in StudioSongStarter.allCases {
                cases.append((starter, allTransforms, rate))
            }
        }
        cases.append((.preludeDMinor, [], 48_000.0))

        for testCase in cases {
            let starter = testCase.starter
            let rate = testCase.rate
            let rateInt = Int(rate)
            let totalFrames = rateInt * durationSeconds

            let snapshot = StudioPlaybackSnapshot(
                bars: StudioSongTemplates.bars(for: starter),
                scale: starter.defaultScale,
                bpm: starter.defaultBpm,
                mutedInstruments: [],
                soloedInstruments: [],
                activeTransforms: testCase.transforms,
                loopSingleBar: false,
                focusedBarIndex: 0
            )

            let dsp = StudioSongDSPState(sampleRate: rate)
            let baseStepSeconds = 60.0 / Double(max(snapshot.bpm, 60)) / 4.0
            let tempoMultiplier = snapshot.hasHalfTime ? 2.0 : 1.0

            var barCursor = 0
            var stepCursor = 0
            var nextStepFrame = 0
            var renderedFrames = 0

            var nanCount = 0
            var infCount = 0
            var peak: Float = 0.0
            var secondEnergy = [Double](repeating: 0.0, count: durationSeconds)
            var secondCounts = [Int](repeating: 0, count: durationSeconds)

            while renderedFrames < totalFrames {
                while nextStepFrame <= renderedFrames {
                    let sourceStep = StudioPureEvaluator.sourceStepIndex(
                        playbackStep: stepCursor,
                        barIndex: barCursor,
                        every2Rev: snapshot.hasEvery2Rev
                    )
                    let events = SongPlaybackClock.collectEvents(
                        forBar: barCursor,
                        sourceStep: sourceStep,
                        config: snapshot,
                        sampleRate: rate
                    )
                    if !events.isEmpty {
                        dsp.enqueue(events)
                    }

                    let swingFactor: Double = snapshot.hasSwing
                        ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                        : 1.0
                    let stepFrames = max(1, Int((baseStepSeconds * tempoMultiplier * swingFactor * rate).rounded()))
                    nextStepFrame += stepFrames

                    stepCursor += 1
                    if stepCursor >= 16 {
                        stepCursor = 0
                        barCursor = (barCursor + 1) % 4
                    }
                }

                let framesToRender = min(chunkFrames, totalFrames - renderedFrames)
                left.withUnsafeMutableBufferPointer { lBuf in
                    right.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: framesToRender, left: lPtr, right: rPtr)
                    }
                }

                for i in 0..<framesToRender {
                    let l = left[i]
                    let r = right[i]
                    if l.isNaN { nanCount += 1 }
                    if r.isNaN { nanCount += 1 }
                    if l.isInfinite { infCount += 1 }
                    if r.isInfinite { infCount += 1 }

                    let absL = abs(l)
                    let absR = abs(r)
                    if absL > peak { peak = absL }
                    if absR > peak { peak = absR }

                    let secIdx = (renderedFrames + i) / rateInt
                    if secIdx < durationSeconds {
                        secondEnergy[secIdx] += Double(l) * Double(l) + Double(r) * Double(r)
                        secondCounts[secIdx] += 2
                    }
                }

                renderedFrames += framesToRender
            }

            let label = "\(starter.rawValue)@\(rateInt)Hz(transforms=\(testCase.transforms.count))"
            XCTAssertEqual(nanCount, 0, "\(label): produced NaN samples")
            XCTAssertEqual(infCount, 0, "\(label): produced Inf samples")
            XCTAssertLessThanOrEqual(peak, 0.98, "\(label): peak \(peak) exceeded 0.98 firewall")

            if starter == .blankCanvas {
                XCTAssertEqual(peak, 0.0, accuracy: 1e-6, "\(label): blank canvas must remain silent")
            } else {
                var minSecondRMS = Double.greatestFiniteMagnitude
                for sec in 0..<durationSeconds {
                    let count = max(1, secondCounts[sec])
                    let rms = sqrt(secondEnergy[sec] / Double(count))
                    if rms < minSecondRMS {
                        minSecondRMS = rms
                    }
                }
                XCTAssertGreaterThan(
                    minSecondRMS,
                    0.005,
                    "\(label): minSecondRMS \(minSecondRMS) dropped below 0.005 (mid-song audio death)"
                )
            }
        }
    }

    // MARK: - 2. AudioBufferList Safety (0-frame, mono, stereo, interleaved, truncated, 4ch guard)

    func testAudioBufferListEdgeCasesAndChannelSafety() {
        let rate = 48_000.0
        let sentinel: Float = 0.777
        let guardTail = 64

        func makeDenseTriggerEvents() -> [StudioSynthTriggerEvent] {
            [
                StudioSynthTriggerEvent(
                    instrument: .piano,
                    frequency: 293.66,
                    drumVoice: .kick,
                    velocity: 0.85,
                    pan: -0.35,
                    durationScale: 1.0,
                    delaySamples: 0
                ),
                StudioSynthTriggerEvent(
                    instrument: .lead,
                    frequency: 587.33,
                    drumVoice: .kick,
                    velocity: 0.85,
                    pan: 0.45,
                    durationScale: 1.0,
                    delaySamples: 0
                ),
                StudioSynthTriggerEvent(
                    instrument: .drums,
                    frequency: 0,
                    drumVoice: .kick,
                    velocity: 0.90,
                    pan: 0.0,
                    durationScale: 1.0,
                    delaySamples: 0
                ),
            ]
        }

        // (a) Idle state returns isSilence == true and zeroes stereo buffers
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            let frames = 256
            var ch0 = [Float](repeating: sentinel, count: frames + guardTail)
            var ch1 = [Float](repeating: sentinel, count: frames + guardTail)
            let abl = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = ch0.withUnsafeMutableBufferPointer { b0 in
                ch1.withUnsafeMutableBufferPointer { b1 in
                    abl[0] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(frames * MemoryLayout<Float>.size),
                        mData: b0.baseAddress
                    )
                    abl[1] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(frames * MemoryLayout<Float>.size),
                        mData: b1.baseAddress
                    )
                    return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
                }
            }
            XCTAssertTrue(isSilence, "Idle DSP should report isSilence == true")
            for i in 0..<frames {
                XCTAssertEqual(ch0[i], 0.0)
                XCTAssertEqual(ch1[i], 0.0)
            }
            for i in frames..<(frames + guardTail) {
                XCTAssertEqual(ch0[i], sentinel, "OOB write past idle stereo buffer ch0")
                XCTAssertEqual(ch1[i], sentinel, "OOB write past idle stereo buffer ch1")
            }
        }

        // (b) frameCount == 0 returns true and does not touch buffers
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            var ch0 = [Float](repeating: sentinel, count: 64)
            var ch1 = [Float](repeating: sentinel, count: 64)
            let abl = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = ch0.withUnsafeMutableBufferPointer { b0 in
                ch1.withUnsafeMutableBufferPointer { b1 in
                    abl[0] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(64 * MemoryLayout<Float>.size),
                        mData: b0.baseAddress
                    )
                    abl[1] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(64 * MemoryLayout<Float>.size),
                        mData: b1.baseAddress
                    )
                    return dsp.render(frameCount: 0, audioBufferList: abl.unsafeMutablePointer)
                }
            }
            XCTAssertTrue(isSilence, "0-frame render must report isSilence == true")
            XCTAssertTrue(ch0.allSatisfy { $0 == sentinel })
            XCTAssertTrue(ch1.allSatisfy { $0 == sentinel })
        }

        // (c) Non-interleaved stereo across 256 / 512 / 1024 frames
        for frames in [256, 512, 1024] {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            var ch0 = [Float](repeating: sentinel, count: frames + guardTail)
            var ch1 = [Float](repeating: sentinel, count: frames + guardTail)
            let abl = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = ch0.withUnsafeMutableBufferPointer { b0 in
                ch1.withUnsafeMutableBufferPointer { b1 in
                    abl[0] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(frames * MemoryLayout<Float>.size),
                        mData: b0.baseAddress
                    )
                    abl[1] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(frames * MemoryLayout<Float>.size),
                        mData: b1.baseAddress
                    )
                    return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
                }
            }
            XCTAssertFalse(isSilence, "Active stereo \(frames)-frame render must not report silence")
            let peakL = ch0[0..<frames].map(abs).max() ?? 0
            let peakR = ch1[0..<frames].map(abs).max() ?? 0
            XCTAssertGreaterThan(peakL, 0.02)
            XCTAssertGreaterThan(peakR, 0.02)
            XCTAssertLessThanOrEqual(peakL, 0.98)
            XCTAssertLessThanOrEqual(peakR, 0.98)
            XCTAssertTrue(ch0[0..<frames].allSatisfy(\.isFinite))
            XCTAssertTrue(ch1[0..<frames].allSatisfy(\.isFinite))
            for i in frames..<(frames + guardTail) {
                XCTAssertEqual(ch0[i], sentinel, "OOB write on ch0 for frames=\(frames)")
                XCTAssertEqual(ch1[i], sentinel, "OOB write on ch1 for frames=\(frames)")
            }
        }

        // (d) Truncated mDataByteSize clamp guard (requests 512 frames, buffer only holds 128)
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            let actualCap = 128
            var ch0 = [Float](repeating: sentinel, count: 512)
            var ch1 = [Float](repeating: sentinel, count: 512)
            let abl = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = ch0.withUnsafeMutableBufferPointer { b0 in
                ch1.withUnsafeMutableBufferPointer { b1 in
                    abl[0] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(actualCap * MemoryLayout<Float>.size),
                        mData: b0.baseAddress
                    )
                    abl[1] = AudioBuffer(
                        mNumberChannels: 1,
                        mDataByteSize: UInt32(actualCap * MemoryLayout<Float>.size),
                        mData: b1.baseAddress
                    )
                    return dsp.render(frameCount: 512, audioBufferList: abl.unsafeMutablePointer)
                }
            }
            XCTAssertFalse(isSilence)
            for i in actualCap..<512 {
                XCTAssertEqual(ch0[i], sentinel, "Clamped ABL wrote past mDataByteSize in ch0 at \(i)")
                XCTAssertEqual(ch1[i], sentinel, "Clamped ABL wrote past mDataByteSize in ch1 at \(i)")
            }
        }

        // (e) Mono 1-buffer ABL (mNumberChannels == 1)
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            let frames = 512
            var mono = [Float](repeating: sentinel, count: frames + guardTail)
            let abl = AudioBufferList.allocate(maximumBuffers: 1)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = mono.withUnsafeMutableBufferPointer { buf in
                abl[0] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frames * MemoryLayout<Float>.size),
                    mData: buf.baseAddress
                )
                return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
            }
            XCTAssertFalse(isSilence)
            let peak = mono[0..<frames].map(abs).max() ?? 0
            XCTAssertGreaterThan(peak, 0.02)
            XCTAssertLessThanOrEqual(peak, 0.98)
            XCTAssertTrue(mono[0..<frames].allSatisfy(\.isFinite))
            for i in frames..<(frames + guardTail) {
                XCTAssertEqual(mono[i], sentinel, "OOB write past mono buffer")
            }
        }

        // (f) Interleaved stereo 1-buffer ABL (mNumberChannels == 2)
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            let frames = 512
            var interleaved = [Float](repeating: sentinel, count: frames * 2 + guardTail)
            let abl = AudioBufferList.allocate(maximumBuffers: 1)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = interleaved.withUnsafeMutableBufferPointer { buf in
                abl[0] = AudioBuffer(
                    mNumberChannels: 2,
                    mDataByteSize: UInt32(frames * 2 * MemoryLayout<Float>.size),
                    mData: buf.baseAddress
                )
                return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
            }
            XCTAssertFalse(isSilence)
            var peakL: Float = 0
            var peakR: Float = 0
            for i in 0..<frames {
                let l = interleaved[i * 2]
                let r = interleaved[i * 2 + 1]
                XCTAssertTrue(l.isFinite && r.isFinite)
                peakL = max(peakL, abs(l))
                peakR = max(peakR, abs(r))
            }
            XCTAssertGreaterThan(peakL, 0.02)
            XCTAssertGreaterThan(peakR, 0.02)
            XCTAssertLessThanOrEqual(peakL, 0.98)
            XCTAssertLessThanOrEqual(peakR, 0.98)
            for i in (frames * 2)..<(frames * 2 + guardTail) {
                XCTAssertEqual(interleaved[i], sentinel, "OOB write past interleaved stereo buffer")
            }
        }

        // (g) 4-channel non-interleaved ABL (channels 2 & 3 must be completely zeroed)
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            let frames = 512
            var ch0 = [Float](repeating: sentinel, count: frames)
            var ch1 = [Float](repeating: sentinel, count: frames)
            var ch2 = [Float](repeating: sentinel, count: frames)
            var ch3 = [Float](repeating: sentinel, count: frames)
            let abl = AudioBufferList.allocate(maximumBuffers: 4)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = ch0.withUnsafeMutableBufferPointer { b0 in
                ch1.withUnsafeMutableBufferPointer { b1 in
                    ch2.withUnsafeMutableBufferPointer { b2 in
                        ch3.withUnsafeMutableBufferPointer { b3 in
                            let byteSize = UInt32(frames * MemoryLayout<Float>.size)
                            abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b0.baseAddress)
                            abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b1.baseAddress)
                            abl[2] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b2.baseAddress)
                            abl[3] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b3.baseAddress)
                            return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
                        }
                    }
                }
            }
            XCTAssertFalse(isSilence)
            XCTAssertGreaterThan(ch0.map(abs).max() ?? 0, 0.02)
            XCTAssertGreaterThan(ch1.map(abs).max() ?? 0, 0.02)
            XCTAssertTrue(ch2.allSatisfy { $0 == 0.0 }, "4ch non-interleaved channel 2 must be zeroed")
            XCTAssertTrue(ch3.allSatisfy { $0 == 0.0 }, "4ch non-interleaved channel 3 must be zeroed")
        }

        // (h) 4-channel interleaved 1-buffer ABL (interleaved channels 2 & 3 must be zeroed)
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(makeDenseTriggerEvents())
            let frames = 256
            var quad = [Float](repeating: sentinel, count: frames * 4 + guardTail)
            let abl = AudioBufferList.allocate(maximumBuffers: 1)
            defer { free(abl.unsafeMutablePointer) }

            let isSilence = quad.withUnsafeMutableBufferPointer { buf in
                abl[0] = AudioBuffer(
                    mNumberChannels: 4,
                    mDataByteSize: UInt32(frames * 4 * MemoryLayout<Float>.size),
                    mData: buf.baseAddress
                )
                return dsp.render(frameCount: frames, audioBufferList: abl.unsafeMutablePointer)
            }
            XCTAssertFalse(isSilence)
            var peakLR: Float = 0
            for i in 0..<frames {
                let base = i * 4
                XCTAssertTrue(quad[base].isFinite && quad[base + 1].isFinite)
                peakLR = max(peakLR, abs(quad[base]), abs(quad[base + 1]))
                XCTAssertEqual(quad[base + 2], 0.0, "4ch interleaved ch2 must be zeroed")
                XCTAssertEqual(quad[base + 3], 0.0, "4ch interleaved ch3 must be zeroed")
            }
            XCTAssertGreaterThan(peakLR, 0.02)
            XCTAssertLessThanOrEqual(peakLR, 0.98)
            for i in (frames * 4)..<(frames * 4 + guardTail) {
                XCTAssertEqual(quad[i], sentinel, "OOB write past 4ch interleaved buffer")
            }
        }
    }

    // MARK: - 3. 128-Event Polyphony Burst + 10ms Master Fade-Out + Clean Decay

    func testPolyphonyBurst128EventsAndTenMsFadeOutAndDecay() {
        let rate = 48_000.0
        let instruments = StudioInstrument.allCases
        let drums = StudioDrumVoice.allCases

        func make128EventBurst() -> [StudioSynthTriggerEvent] {
            var events: [StudioSynthTriggerEvent] = []
            events.reserveCapacity(128)
            for i in 0..<128 {
                let inst = instruments[i % instruments.count]
                let drum = drums[i % drums.count]
                let midi = 48 + (i % 36)
                let freq = StudioMusicalScale.frequency(forMidi: midi)
                let pan = Float(((i % 11) - 5)) * 0.18
                let vel = Float(0.60 + Double(i % 5) * 0.09)
                events.append(
                    StudioSynthTriggerEvent(
                        instrument: inst,
                        frequency: freq,
                        drumVoice: drum,
                        velocity: vel,
                        pan: pan,
                        durationScale: 1.0,
                        delaySamples: (i % 4) * 16
                    )
                )
            }
            return events
        }

        // Part A: 128-event burst + 10ms master fade-out ramp
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(make128EventBurst())

            var left = [Float](repeating: 0, count: 512)
            var right = [Float](repeating: 0, count: 512)
            var burstPeak: Float = 0

            for _ in 0..<4 {
                left.withUnsafeMutableBufferPointer { lBuf in
                    right.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: 512, left: lPtr, right: rPtr)
                    }
                }
                for i in 0..<512 {
                    XCTAssertTrue(left[i].isFinite && right[i].isFinite)
                    burstPeak = max(burstPeak, abs(left[i]), abs(right[i]))
                }
            }
            XCTAssertGreaterThan(burstPeak, 0.05, "128-event burst should produce audible signal")
            XCTAssertLessThanOrEqual(burstPeak, 0.98, "128-event burst peak \(burstPeak) exceeded 0.98")

            // Trigger 10ms master fade-out and render 20ms (960 frames @ 48kHz)
            dsp.requestFadeOutAndClear()
            let fadeWindowFrames = 960
            var fadeL = [Float](repeating: 0, count: fadeWindowFrames)
            var fadeR = [Float](repeating: 0, count: fadeWindowFrames)
            fadeL.withUnsafeMutableBufferPointer { lBuf in
                fadeR.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    dsp.renderOffline(frameCount: fadeWindowFrames, left: lPtr, right: rPtr)
                }
            }
            for i in 0..<fadeWindowFrames {
                XCTAssertTrue(fadeL[i].isFinite && fadeR[i].isFinite)
                XCTAssertLessThanOrEqual(abs(fadeL[i]), 0.98)
                XCTAssertLessThanOrEqual(abs(fadeR[i]), 0.98)
            }
            // Past 10ms (~480 frames), output must reach exact 0.0
            XCTAssertEqual(fadeL[fadeWindowFrames - 1], 0.0, accuracy: 1e-6, "Fade-out tail L must reach 0.0")
            XCTAssertEqual(fadeR[fadeWindowFrames - 1], 0.0, accuracy: 1e-6, "Fade-out tail R must reach 0.0")

            // Verify subsequent callback reports silence via ABL
            let abl = AudioBufferList.allocate(maximumBuffers: 2)
            defer { free(abl.unsafeMutablePointer) }
            let isSilenceAfterFade = left.withUnsafeMutableBufferPointer { b0 in
                right.withUnsafeMutableBufferPointer { b1 in
                    let byteSize = UInt32(512 * MemoryLayout<Float>.size)
                    abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b0.baseAddress)
                    abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteSize, mData: b1.baseAddress)
                    return dsp.render(frameCount: 512, audioBufferList: abl.unsafeMutablePointer)
                }
            }
            XCTAssertTrue(isSilenceAfterFade, "Post-fade callback must report isSilence == true")
        }

        // Part B: 128-event burst natural decay over 3.0s back to < 1e-4
        do {
            let dsp = StudioSongDSPState(sampleRate: rate)
            dsp.enqueue(make128EventBurst())

            let chunkFrames = 512
            let totalFrames = Int(rate * 3.0)
            var left = [Float](repeating: 0, count: chunkFrames)
            var right = [Float](repeating: 0, count: chunkFrames)
            var overallPeak: Float = 0
            var finalChunkPeak: Float = 0

            var rendered = 0
            while rendered < totalFrames {
                let count = min(chunkFrames, totalFrames - rendered)
                left.withUnsafeMutableBufferPointer { lBuf in
                    right.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: count, left: lPtr, right: rPtr)
                    }
                }
                var chunkPeak: Float = 0
                for i in 0..<count {
                    XCTAssertTrue(left[i].isFinite && right[i].isFinite)
                    chunkPeak = max(chunkPeak, abs(left[i]), abs(right[i]))
                }
                overallPeak = max(overallPeak, chunkPeak)
                rendered += count
                if rendered >= totalFrames {
                    finalChunkPeak = chunkPeak
                }
            }
            XCTAssertLessThanOrEqual(overallPeak, 0.98)
            XCTAssertLessThan(finalChunkPeak, 1e-4, "Natural decay after 3s must drop below 1e-4 (got \(finalChunkPeak))")
        }
    }

    // MARK: - 4. RT CPU Headroom (< 2.0ms for 512 frames @ 48kHz, worst-case Bar 4 + .arp)

    func testRealTimeCPUHeadroomUnder2msFor512FramesAt48kHz() {
        let rate = 48_000.0
        let frames = 512
        let snapshot = StudioPlaybackSnapshot(
            bars: StudioSongTemplates.preludeDMinor,
            scale: .dMinorPentatonic,
            bpm: 104,
            mutedInstruments: [],
            soloedInstruments: [],
            activeTransforms: [.arp],
            loopSingleBar: true,
            focusedBarIndex: 3
        )

        let dsp = StudioSongDSPState(sampleRate: rate)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)

        let stepFrames = Int(((60.0 / Double(snapshot.bpm) / 4.0) * rate).rounded())
        var stepCursor = 0
        var nextStepFrame = 0
        var renderedFrames = 0

        // Warm up SineLUT and saturate realistic Bar 4 polyphony over 1 full pass of Bar 4 (16 steps)
        let warmupFrames = stepFrames * 16
        while renderedFrames < warmupFrames {
            while nextStepFrame <= renderedFrames {
                let events = SongPlaybackClock.collectEvents(
                    forBar: 3,
                    sourceStep: stepCursor,
                    config: snapshot,
                    sampleRate: rate
                )
                if !events.isEmpty {
                    dsp.enqueue(events)
                }
                nextStepFrame += stepFrames
                stepCursor = (stepCursor + 1) % 16
            }
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    dsp.renderOffline(frameCount: frames, left: lPtr, right: rPtr)
                }
            }
            renderedFrames += frames
        }

        // Measure 2 full loops of worst-case Bar 4 (`preludeDMinor` + `.arp`) in 512-frame callbacks
        let measureEndFrame = renderedFrames + (stepFrames * 32)
        var measuredCallbacks = 0
        var totalNanoseconds: UInt64 = 0
        var maxCallbackMs: Double = 0
        var peak: Float = 0

        while renderedFrames < measureEndFrame {
            while nextStepFrame <= renderedFrames {
                let events = SongPlaybackClock.collectEvents(
                    forBar: 3,
                    sourceStep: stepCursor,
                    config: snapshot,
                    sampleRate: rate
                )
                if !events.isEmpty {
                    dsp.enqueue(events)
                }
                nextStepFrame += stepFrames
                stepCursor = (stepCursor + 1) % 16
            }

            let t0 = DispatchTime.now().uptimeNanoseconds
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    dsp.renderOffline(frameCount: frames, left: lPtr, right: rPtr)
                }
            }
            let t1 = DispatchTime.now().uptimeNanoseconds
            let elapsedNs = t1 &- t0
            totalNanoseconds &+= elapsedNs
            measuredCallbacks += 1
            let elapsedMs = Double(elapsedNs) / 1_000_000.0
            if elapsedMs > maxCallbackMs {
                maxCallbackMs = elapsedMs
            }

            for i in 0..<frames {
                XCTAssertTrue(left[i].isFinite && right[i].isFinite)
                peak = max(peak, abs(left[i]), abs(right[i]))
            }
            renderedFrames += frames
        }

        let avgMs = (Double(totalNanoseconds) / Double(max(1, measuredCallbacks))) / 1_000_000.0
        print(String(format: "[StrudelSongDSPTests] 512f@48kHz Bar4+.arp RT CPU (%d cb): avg=%.4f ms, max=%.4f ms, peak=%.4f", measuredCallbacks, avgMs, maxCallbackMs, peak))

        XCTAssertGreaterThan(peak, 0.05)
        XCTAssertLessThanOrEqual(peak, 0.98)
        XCTAssertLessThan(
            avgMs,
            2.0,
            String(format: "Average 512-frame @ 48kHz RT render %.4f ms exceeded 2.0 ms budget", avgMs)
        )
    }
}
