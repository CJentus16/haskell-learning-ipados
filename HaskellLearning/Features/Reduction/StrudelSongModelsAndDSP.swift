import AVFoundation
import Observation
import SwiftUI
import os

// MARK: - ====================================================================
// MARK: - INSTRUMENT 4: STRUDEL STUDIO (Multi-Instrument 4-Bar Pure-Functional Song Composer)
// MARK: - ====================================================================

internal enum StudioInstrument: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case lead = 0
    case piano = 1
    case bass = 2
    case pad = 3
    case drums = 4

    var id: Int { rawValue }

    var shortName: String {
        switch self {
        case .lead: return "主奏"
        case .piano: return "电钢"
        case .bass: return "贝斯"
        case .pad: return "弦乐"
        case .drums: return "鼓组"
        }
    }

    var fullName: String {
        switch self {
        case .lead: return "主奏合成器"
        case .piano: return "电钢和弦"
        case .bass: return "深沉贝斯"
        case .pad: return "氛围弦乐"
        case .drums: return "打击鼓组"
        }
    }

    var codeName: String {
        switch self {
        case .lead: return "lead"
        case .piano: return "epiano"
        case .bass: return "bass"
        case .pad: return "pad"
        case .drums: return "drums"
        }
    }

    var iconName: String {
        switch self {
        case .lead: return "waveform.path"
        case .piano: return "pianokeys"
        case .bass: return "tuningfork"
        case .pad: return "wind"
        case .drums: return "circle.hexagongrid"
        }
    }

    var isMelodic: Bool {
        self != .drums
    }

    var rowCount: Int {
        isMelodic ? 8 : StudioDrumVoice.allCases.count
    }

    /// Semitone shift relative to Lead's base register (octave 4).
    var registerSemitoneOffset: Int {
        switch self {
        case .lead: return 0
        case .piano: return -12
        case .bass: return -24
        case .pad: return -12
        case .drums: return 0
        }
    }

    /// Distinct, harmonious per-voice studio instrument colors (WCAG-calibrated for 柔白 & 墨夜)
    /// so musical note data NEVER visually collides with the sole `#2B4ACB` primary transport CTA.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch self {
        case .lead:
            // Slate-indigo (#3E5C9A Light / #7E9EE0 Dark)
            return palette.isDark
                ? Color(red: 0x7E / 255.0, green: 0x9E / 255.0, blue: 0xE0 / 255.0)
                : Color(red: 0x3E / 255.0, green: 0x5C / 255.0, blue: 0x9A / 255.0)
        case .piano:
            // Deep teal (#1F6A73 Light / #66B8C2 Dark)
            return palette.isDark
                ? Color(red: 0x66 / 255.0, green: 0xB8 / 255.0, blue: 0xC2 / 255.0)
                : Color(red: 0x1F / 255.0, green: 0x6A / 255.0, blue: 0x73 / 255.0)
        case .bass:
            // Warm ochre (#8E6334 Light / #D4A46A Dark)
            return palette.isDark
                ? Color(red: 0xD4 / 255.0, green: 0xA4 / 255.0, blue: 0x6A / 255.0)
                : Color(red: 0x8E / 255.0, green: 0x63 / 255.0, blue: 0x34 / 255.0)
        case .pad:
            // Muted plum (#6A4B8A Light / #B292D6 Dark)
            return palette.isDark
                ? Color(red: 0xB2 / 255.0, green: 0x92 / 255.0, blue: 0xD6 / 255.0)
                : Color(red: 0x6A / 255.0, green: 0x4B / 255.0, blue: 0x8A / 255.0)
        case .drums:
            // Terracotta (#B04A3A Light / #E07A68 Dark)
            return palette.isDark
                ? Color(red: 0xE0 / 255.0, green: 0x7A / 255.0, blue: 0x68 / 255.0)
                : Color(red: 0xB0 / 255.0, green: 0x4A / 255.0, blue: 0x3A / 255.0)
        }
    }
}

internal enum StudioDrumVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3
    case clap = 4

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        case .clap: return "cp"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        case .clap: return "拍手"
        }
    }

    var rowLabel: String {
        "\(codeLabel) \(chineseName)"
    }
}

internal enum StudioMusicalScale: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dMinorPentatonic = "dMinPent"
    case cMajor = "cMaj"
    case aNaturalMinor = "aMin"
    case dDorian = "dDor"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dMinorPentatonic: return "D 小调五声"
        case .cMajor: return "C 大调"
        case .aNaturalMinor: return "A 自然小调"
        case .dDorian: return "D 多利亚"
        }
    }

    var shortCode: String {
        switch self {
        case .dMinorPentatonic: return "D:minorPent"
        case .cMajor: return "C:major"
        case .aNaturalMinor: return "A:minor"
        case .dDorian: return "D:dorian"
        }
    }

    /// Lead register root MIDI note (D4=62, C4=60, A4=69).
    var leadRootMidi: Int {
        switch self {
        case .dMinorPentatonic: return 62
        case .cMajor: return 60
        case .aNaturalMinor: return 69
        case .dDorian: return 62
        }
    }

    /// 8 ascending scale-degree semitone offsets (degree 0 = lowest, degree 7 = highest).
    var semitoneIntervals: [Int] {
        switch self {
        case .dMinorPentatonic:
            return [0, 3, 5, 7, 10, 12, 15, 19] // D4, F4, G4, A4, C5, D5, F5, A5
        case .cMajor:
            return [0, 2, 4, 5, 7, 9, 11, 12]   // C4, D4, E4, F4, G4, A4, B4, C5
        case .aNaturalMinor:
            return [0, 2, 3, 5, 7, 8, 10, 12]   // A4, B4, C5, D5, E5, F5, G5, A5
        case .dDorian:
            return [0, 2, 3, 5, 7, 9, 10, 12]   // D4, E4, F4, G4, A4, B4, C5, D5
        }
    }

    func midiNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> Int {
        let clamped = min(max(degree, 0), semitoneIntervals.count - 1)
        return leadRootMidi + semitoneIntervals[clamped] + instrument.registerSemitoneOffset + transposeSemitones
    }

    static func frequency(forMidi midi: Int) -> Double {
        440.0 * pow(2.0, Double(midi - 69) / 12.0)
    }

    static func noteName(forMidi midi: Int, lowercase: Bool = false) -> String {
        let names = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        let pc = ((midi % 12) + 12) % 12
        let octave = (midi / 12) - 1
        let raw = "\(names[pc])\(octave)"
        return lowercase ? raw.lowercased() : raw
    }

    func displayLabel(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: false)
    }

    func strudelNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: true)
    }
}

internal enum StudioSongTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case swing
    case every2Rev
    case transposePlus2
    case arp
    case halfTime

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .swing: return "swing"
        case .every2Rev: return "every 2 rev"
        case .transposePlus2: return "transpose (+2)"
        case .arp: return "arp"
        case .halfTime: return "halfTime"
        }
    }

    var chineseCaption: String {
        switch self {
        case .swing: return "摇摆律动"
        case .every2Rev: return "偶节镜像"
        case .transposePlus2: return "全曲升调"
        case .arp: return "和弦琶音化"
        case .halfTime: return "半速氛围"
        }
    }
}

internal enum StudioSongStarter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case euclideanMinimal
    case ambientPolyphony
    case acidBass
    case chiptuneArp
    case preludeDMinor
    case blankCanvas

    var id: String { rawValue }

    /// The 4 Wave-27 curated musical templates presented prominently in the template menu.
    static let curatedTemplates: [StudioSongStarter] = [
        .euclideanMinimal,
        .ambientPolyphony,
        .acidBass,
        .chiptuneArp,
    ]

    /// Graceful migration from legacy `"minimalGroove"` drafts.
    static func fromStored(_ raw: String) -> StudioSongStarter {
        if raw == "minimalGroove" { return .euclideanMinimal }
        return StudioSongStarter(rawValue: raw) ?? .preludeDMinor
    }

    var pickerLabel: String {
        switch self {
        case .euclideanMinimal: return "欧几里得极简"
        case .ambientPolyphony: return "环境复调"
        case .acidBass: return "酸性贝斯"
        case .chiptuneArp: return "芯片琶音"
        case .preludeDMinor: return "默认示范曲"
        case .blankCanvas: return "空白画布"
        }
    }

    var songTitle: String {
        switch self {
        case .euclideanMinimal: return "《欧几里得极简》"
        case .ambientPolyphony: return "《环境复调》"
        case .acidBass: return "《酸性贝斯》"
        case .chiptuneArp: return "《芯片琶音》"
        case .preludeDMinor: return "《λ 晨光回响》"
        case .blankCanvas: return "《自由空白画布》"
        }
    }

    var songSubtitle: String {
        switch self {
        case .euclideanMinimal: return "Euclidean Minimal · D Dorian"
        case .ambientPolyphony: return "Ambient Polyphony · C Major"
        case .acidBass: return "Acid Bassline · A Minor"
        case .chiptuneArp: return "Chiptune Arpeggio · D Minor"
        case .preludeDMinor: return "Prelude in D Minor"
        case .blankCanvas: return "From-Scratch 4-Bar Studio"
        }
    }

    var defaultScale: StudioMusicalScale {
        switch self {
        case .euclideanMinimal: return .dDorian
        case .ambientPolyphony: return .cMajor
        case .acidBass: return .aNaturalMinor
        case .chiptuneArp: return .dMinorPentatonic
        case .preludeDMinor: return .dMinorPentatonic
        case .blankCanvas: return .dMinorPentatonic
        }
    }

    var defaultBpm: Int {
        switch self {
        case .euclideanMinimal: return 118
        case .ambientPolyphony: return 88
        case .acidBass: return 132
        case .chiptuneArp: return 132
        case .preludeDMinor: return 104
        case .blankCanvas: return 104
        }
    }

    var defaultTransforms: [StudioSongTransform] {
        switch self {
        case .chiptuneArp: return [.arp]
        case .ambientPolyphony: return [.halfTime]
        default: return []
        }
    }
}

internal enum StudioDraftSlot: String, CaseIterable, Identifiable, Hashable, Sendable {
    case slot1 = "slot_1"
    case slot2 = "slot_2"
    case slot3 = "slot_3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slot1: return "曲目 1"
        case .slot2: return "曲目 2"
        case .slot3: return "曲目 3"
        }
    }
}

internal struct StudioExportedWAVItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

/// Pure 16-step polyphonic track pattern.
/// Melodic tracks store active pitch degrees (`0..<8`); drums store `StudioDrumVoice.rawValue` (`0..<5`).
internal struct StudioTrackPattern: Equatable, Sendable, Codable {
    var steps: [Set<Int>]

    init(steps: [Set<Int>] = Array(repeating: [], count: 16)) {
        if steps.count == 16 {
            self.steps = steps
        } else {
            var normalized = Array(repeating: Set<Int>(), count: 16)
            for idx in 0..<min(16, steps.count) {
                normalized[idx] = steps[idx]
            }
            self.steps = normalized
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let decoded = try container.decode([[Int]].self)
        var normalized = Array(repeating: Set<Int>(), count: 16)
        for idx in 0..<min(16, decoded.count) {
            normalized[idx] = Set(decoded[idx])
        }
        self.steps = normalized
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(steps.map { $0.sorted() })
    }

    static let empty = StudioTrackPattern()

    var noteCount: Int {
        steps.reduce(0) { $0 + $1.count }
    }

    var isEmpty: Bool {
        steps.allSatisfy(\.isEmpty)
    }

    mutating func toggle(step: Int, value: Int) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if steps[step].contains(value) {
            steps[step].remove(value)
            return false
        } else {
            steps[step].insert(value)
            return true
        }
    }

    mutating func set(step: Int, value: Int, active: Bool) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if active {
            return steps[step].insert(value).inserted
        } else {
            return steps[step].remove(value) != nil
        }
    }

    static func fromMap(_ map: [Int: [Int]]) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for (step, values) in map where (0..<16).contains(step) {
            result[step].formUnion(values)
        }
        return StudioTrackPattern(steps: result)
    }

    static func drums(
        kick: [Int] = [],
        snare: [Int] = [],
        hat: [Int] = [],
        rim: [Int] = [],
        clap: [Int] = []
    ) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for s in kick where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.kick.rawValue) }
        for s in snare where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.snare.rawValue) }
        for s in hat where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.hat.rawValue) }
        for s in rim where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.rim.rawValue) }
        for s in clap where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.clap.rawValue) }
        return StudioTrackPattern(steps: result)
    }
}

/// Complete 5-instrument bar (16 steps per instrument).
internal struct StudioSongBar: Equatable, Sendable, Codable {
    var lead: StudioTrackPattern = .empty
    var piano: StudioTrackPattern = .empty
    var bass: StudioTrackPattern = .empty
    var pad: StudioTrackPattern = .empty
    var drums: StudioTrackPattern = .empty

    static let empty = StudioSongBar()

    subscript(_ instrument: StudioInstrument) -> StudioTrackPattern {
        get {
            switch instrument {
            case .lead: return lead
            case .piano: return piano
            case .bass: return bass
            case .pad: return pad
            case .drums: return drums
            }
        }
        set {
            switch instrument {
            case .lead: lead = newValue
            case .piano: piano = newValue
            case .bass: bass = newValue
            case .pad: pad = newValue
            case .drums: drums = newValue
            }
        }
    }

    var totalNoteCount: Int {
        lead.noteCount + piano.noteCount + bass.noteCount + pad.noteCount + drums.noteCount
    }
}

/// Curated 4-bar song templates for instant inspiration & blank-canvas composition.
internal enum StudioSongTemplates {
    static let barSectionTags: [String] = ["引子", "律动", "主奏", "高潮"]

    /// Default Template: 《λ 晨光回响 · Prelude in D Minor》
    /// 4-bar structured arrangement across all 5 instruments in D Minor Pentatonic at 104 BPM:
    /// - Bar 1 (Intro): Lush Electric Piano Dm7/Fadd9 chords + warm Pad + light Hi-Hat pulse
    /// - Bar 2 (Groove): Deep Bassline + Kick/Snare/Rim groove enters beneath chords + pickup lead
    /// - Bar 3 (Lead): Memorable D-minor pentatonic Lead Synth melody over full arrangement
    /// - Bar 4 (Climax & Turnaround): Expressive melodic peak + Clap accent cycling into Bar 1
    static let preludeDMinor: [StudioSongBar] = [
        // Bar 1: Intro (Lush chords + warm pad + airy hat pulse)
        StudioSongBar(
            lead: .empty,
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7 (D3 F3 A3 C4)
                6: [1, 3, 4],      // Syncopated gentle comp
                8: [1, 3, 4, 6],   // Fadd/Dm upper bloom (F3 A3 C4 F4)
                14: [2, 3, 5]      // Gsus/D passing shimmer
            ]),
            bass: .empty,
            pad: .fromMap([
                0: [0, 3],         // Warm D3 + A3 open fifth swell
                8: [1, 4]          // Warm F3 + C4 fifth swell
            ]),
            drums: .drums(
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [14]
            )
        ),
        // Bar 2: Groove (Deep bassline + Kick/Snare/Rim enters under chords)
        StudioSongBar(
            lead: .fromMap([
                14: [3],           // Subtle melodic pickup A4 -> C5 into Bar 3
                15: [4]
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                6: [0, 1, 3],      // Warm comp
                8: [2, 4, 5],      // Gm7sus4 / C9sus4
                12: [3, 4, 5]      // Am7/D resolve
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [1],            // F2
                8: [2],            // G2
                10: [3],           // A2
                12: [4],           // C3
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3],         // D3 + A3
                8: [2, 5]          // G3 + D4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [3, 11, 15]
            )
        ),
        // Bar 3: Lead (Memorable D-minor pentatonic melody over full groove)
        StudioSongBar(
            lead: .fromMap([
                0: [5],            // D5
                2: [6],            // F5
                3: [5],            // D5
                4: [4],            // C5
                6: [3],            // A4
                8: [5],            // D5
                10: [4],           // C5
                12: [2],           // G4
                14: [3]            // A4
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                4: [1, 3, 4],
                8: [1, 2, 4, 5],   // F6/9
                12: [2, 3, 5]      // Gsus
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [3],            // A2
                8: [1],            // F2
                10: [2],           // G2
                12: [2],           // G2
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],      // D3-A3-D4 lush shimmer
                8: [1, 4]          // F3-C4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [2, 7, 11]
            )
        ),
        // Bar 4: Climax & Turnaround (Expressive peak + Clap accent cycling into Bar 1)
        StudioSongBar(
            lead: .fromMap([
                0: [7],            // A5 climax peak
                2: [6],            // F5
                4: [5],            // D5
                6: [4],            // C5
                8: [6],            // F5
                10: [5],           // D5
                11: [4],           // C5
                12: [3],           // A4
                14: [2],           // G4
                15: [3]            // A4 turnaround
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 5],   // Wide Dm
                6: [1, 3, 4],
                8: [2, 4, 5, 6],   // Gm9 color
                12: [3, 4, 6],     // Am7 turnaround
                14: [3, 5]         // A-D cadence
            ]),
            bass: .fromMap([
                0: [0],            // D2
                4: [1],            // F2
                6: [2],            // G2
                8: [2],            // G2
                10: [3],           // A2
                12: [3],           // A2
                14: [4],           // C3
                15: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],
                8: [3, 4, 5]
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10, 14],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
                rim: [3, 9, 13],
                clap: [4, 12, 15]
            )
        )
    ]

    /// Curated Template 1: 《欧几里得极简 · Euclidean Minimal》
    /// Crisp E(5,16) kick & E(7,16) rim polyrhythms with sparse D-Dorian Rhodes stabs & sub-bass pulse.
    static let euclideanMinimal: [StudioSongBar] = {
        let drumA = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 12],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [0, 2, 5, 7, 9, 12, 14]
        )
        let drumB = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 13],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            rim: [0, 2, 5, 7, 9, 12, 14],
            clap: [12, 15]
        )
        let bassA = StudioTrackPattern.fromMap([0: [0], 6: [0], 10: [3], 12: [4]])
        let bassB = StudioTrackPattern.fromMap([0: [0], 3: [2], 10: [4], 12: [3], 14: [2]])
        let pianoA = StudioTrackPattern.fromMap([0: [0, 2, 4], 6: [0, 2, 5], 12: [2, 4, 6]])
        let pianoB = StudioTrackPattern.fromMap([0: [0, 2, 4], 8: [1, 3, 5], 14: [2, 4, 6]])
        let leadB = StudioTrackPattern.fromMap([0: [4], 3: [5], 6: [7], 10: [5], 12: [4], 14: [2]])
        return [
            StudioSongBar(lead: .empty, piano: pianoA, bass: bassA, pad: .empty, drums: drumA),
            StudioSongBar(lead: .fromMap([10: [4], 12: [5], 14: [4]]), piano: pianoB, bass: bassA, pad: .fromMap([0: [0, 4]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoA, bass: bassB, pad: .fromMap([0: [0, 4], 8: [2, 5]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoB, bass: bassB, pad: .fromMap([0: [0, 4], 8: [3, 6]]), drums: drumB)
        ]
    }()

    /// Curated Template 2: 《环境复调 · Ambient Polyphony》
    /// Lush C-Major shimmering pad fifths, gentle Rhodes counter-melody, floating bell lead, subtle rim pulse.
    static let ambientPolyphony: [StudioSongBar] = [
        StudioSongBar(
            lead: .fromMap([0: [4], 6: [6], 12: [7]]),
            piano: .fromMap([0: [0, 2, 4], 4: [4], 8: [2, 4, 6], 12: [5]]),
            bass: .fromMap([0: [0], 8: [3]]),
            pad: .fromMap([0: [0, 4], 8: [2, 6]]),
            drums: .drums(hat: [4, 12], rim: [0, 10])
        ),
        StudioSongBar(
            lead: .fromMap([2: [5], 8: [4], 14: [2]]),
            piano: .fromMap([0: [1, 3, 5], 6: [4], 10: [2, 4, 7]]),
            bass: .fromMap([0: [1], 8: [4]]),
            pad: .fromMap([0: [1, 5], 8: [0, 4]]),
            drums: .drums(hat: [4, 12], rim: [6, 14])
        ),
        StudioSongBar(
            lead: .fromMap([0: [7], 4: [6], 8: [4], 12: [5], 14: [7]]),
            piano: .fromMap([0: [0, 2, 4, 6], 8: [3, 5, 7]]),
            bass: .fromMap([0: [0], 8: [5]]),
            pad: .fromMap([0: [0, 4, 7], 8: [3, 5]]),
            drums: .drums(kick: [0, 8], hat: [4, 12], rim: [2, 10])
        ),
        StudioSongBar(
            lead: .fromMap([0: [6], 6: [4], 10: [2], 14: [4]]),
            piano: .fromMap([0: [2, 4, 6], 8: [0, 2, 4]]),
            bass: .fromMap([0: [4], 8: [0]]),
            pad: .fromMap([0: [2, 5], 8: [0, 4]]),
            drums: .drums(kick: [0], hat: [4, 12], rim: [8, 14])
        )
    ]

    /// Curated Template 3: 《酸性贝斯 · Acid Bassline》
    /// Driving 16th-step syncopated A-Minor bass groove with four-on-the-floor kick, crisp claps & staccato accents.
    static let acidBass: [StudioSongBar] = {
        let drumMain = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12],
            snare: [4, 12],
            hat: [2, 6, 10, 14, 15],
            clap: [4, 12]
        )
        let drumFill = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12, 14],
            snare: [4, 12, 15],
            hat: [2, 6, 10, 14],
            rim: [11, 13],
            clap: [4, 12, 14, 15]
        )
        let acidA = StudioTrackPattern.fromMap([
            0: [0], 2: [0], 3: [2], 4: [0], 6: [4], 7: [3],
            8: [0], 10: [0], 11: [5], 12: [4], 14: [2], 15: [0]
        ])
        let acidB = StudioTrackPattern.fromMap([
            0: [0], 2: [2], 3: [4], 4: [5], 6: [4], 7: [2],
            8: [3], 10: [2], 11: [0], 12: [4], 14: [6], 15: [4]
        ])
        let stab = StudioTrackPattern.fromMap([2: [0, 2, 4], 10: [0, 2, 4]])
        let leadAccent = StudioTrackPattern.fromMap([0: [7], 6: [5], 10: [4], 14: [5]])
        return [
            StudioSongBar(lead: .empty, piano: .empty, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: .empty, piano: stab, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: leadAccent, piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumMain),
            StudioSongBar(lead: .fromMap([0: [7], 3: [6], 6: [5], 8: [7], 12: [4], 14: [6]]), piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumFill)
        ]
    }()

    /// Curated Template 4: 《芯片琶音 · Chiptune Arpeggio》
    /// Bright 8-bit inspired D-Minor Pentatonic arpeggios paired with `.arp` combinator and punchy crisp drums.
    static let chiptuneArp: [StudioSongBar] = {
        let chipDrum = StudioTrackPattern.drums(
            kick: [0, 6, 8, 14],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [3, 11]
        )
        let chipFill = StudioTrackPattern.drums(
            kick: [0, 6, 8, 10, 14],
            snare: [4, 12, 15],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            clap: [12, 14]
        )
        return [
            StudioSongBar(
                lead: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [1, 4, 6]]),
                piano: .fromMap([0: [0, 3, 5], 8: [1, 4, 6]]),
                bass: .fromMap([0: [0], 4: [0], 8: [1], 12: [2]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [3, 5, 7], 4: [2, 4, 6], 8: [1, 3, 5], 12: [0, 3, 5]]),
                piano: .fromMap([0: [2, 4, 6], 8: [0, 3, 5]]),
                bass: .fromMap([0: [2], 4: [2], 8: [3], 12: [0]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [5], 2: [6], 4: [7], 6: [5], 8: [6], 10: [5], 12: [4], 14: [3]]),
                piano: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [3, 5, 7]]),
                bass: .fromMap([0: [0], 2: [0], 4: [1], 6: [1], 8: [2], 10: [2], 12: [3], 14: [3]]),
                pad: .fromMap([0: [0, 3], 8: [2, 5]]),
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [7], 2: [5], 4: [6], 6: [4], 8: [5, 7], 12: [3, 5, 7]]),
                piano: .fromMap([0: [1, 4, 6], 8: [2, 4, 7]]),
                bass: .fromMap([0: [1], 4: [2], 8: [3], 12: [4], 14: [3]]),
                pad: .fromMap([0: [1, 4], 8: [3, 5]]),
                drums: chipFill
            )
        ]
    }()

    /// Completely blank 4-bar canvas for 100% from-scratch creation.
    static let blankCanvas: [StudioSongBar] = Array(repeating: .empty, count: 4)

    static func bars(for starter: StudioSongStarter) -> [StudioSongBar] {
        switch starter {
        case .euclideanMinimal: return euclideanMinimal
        case .ambientPolyphony: return ambientPolyphony
        case .acidBass: return acidBass
        case .chiptuneArp: return chiptuneArp
        case .preludeDMinor: return preludeDMinor
        case .blankCanvas: return blankCanvas
        }
    }
}

/// Pure functional evaluation of `arp` unfolding (non-destructive: original chords remain intact).
internal enum StudioPureEvaluator {
    /// Returns `(directSteps, arpEchoSteps)` for a given bar & instrument.
    /// When `arp` is active on melodic tracks (`piano`, `pad`, `lead`), chords with >= 2 notes
    /// unfold gracefully across subsequent empty steps so users both see and hear the arpeggio.
    static func evaluateArp(
        pattern: StudioTrackPattern,
        instrument: StudioInstrument,
        arpEnabled: Bool
    ) -> (primary: [Set<Int>], arpEchoes: [Set<Int>]) {
        guard arpEnabled && instrument.isMelodic else {
            return (pattern.steps, Array(repeating: [], count: 16))
        }

        var primary = pattern.steps
        var echoes = Array(repeating: Set<Int>(), count: 16)

        for step in 0..<16 {
            let chord = pattern.steps[step].sorted()
            guard chord.count >= 2 else { continue }
            // Keep lowest chord tone on the origin step, unfold upper tones onto consecutive open steps
            primary[step] = [chord[0]]
            for offset in 1..<chord.count {
                let targetStep = step + offset
                guard targetStep < 16 else { break }
                if pattern.steps[targetStep].isEmpty {
                    echoes[targetStep].insert(chord[offset])
                } else {
                    // Preserve harmony if the next step already carries user notes
                    primary[step].insert(chord[offset])
                }
            }
        }
        return (primary, echoes)
    }

    /// Maps playback step `0...15` to source pattern step accounting for `every 2 rev`.
    static func sourceStepIndex(playbackStep: Int, barIndex: Int, every2Rev: Bool) -> Int {
        if every2Rev && (barIndex % 2 == 1) {
            return 15 - playbackStep
        }
        return playbackStep
    }
}

// MARK: - Pure-Swift Real-Time Polyphonic Multi-Instrument DSP Engine

internal struct StudioSynthTriggerEvent: Sendable {
    let instrument: StudioInstrument
    let frequency: Double          // Hz for melodic voices
    let drumVoice: StudioDrumVoice // Used when instrument == .drums
    let velocity: Float            // 0.0 ... 1.0
    let pan: Float                 // -1.0 (L) ... +1.0 (R)
    let durationScale: Double      // 1.0 normal, ~1.45 in halfTime
    let delaySamples: Int          // Sample-accurate micro-roll for arp chords
}

/// Lightweight JSON-serializable user composition draft for `StrudelSongStudioView`.
internal struct StrudelSongStudioDraft: Codable, Equatable {
    var version: Int = 1
    var bpm: Int
    var bars: [StudioSongBar]
    var mutedInstruments: [Int]
    var soloedInstruments: [Int]
    var selectedInstrument: Int
    var selectedScale: String
    var activeStarter: String
    var activeTransforms: [String]
    var editingBarIndex: Int
    var loopSingleBar: Bool
    var isUserEdited: Bool
}

/// Thread-safe, zero-allocation steady-state DSP voice mixer invoked on the CoreAudio render thread.
internal final class StudioSongDSPState: @unchecked Sendable {
    private static let maxPendingEvents = 128

    private struct PendingQueue {
        var events: [StudioSynthTriggerEvent] = []
        var clearRequested: Bool = false

        init() {
            events.reserveCapacity(StudioSongDSPState.maxPendingEvents)
        }
    }

    /// Precomputed per-sample multiplicative exponential decay factors (computed ONCE at init).
    private struct DecayFactors {
        let leadHarm: Float
        let leadMain: Float
        let pianoSecond: Float
        let pianoTine: Float
        let pianoMain: Float
        let bassBody: Float
        let bassPluck: Float
        let bassMain: Float
        let padSustain: Float
        let kickSweep: Float
        let kickBody: Float
        let kickClick: Float
        let snareShell: Float
        let snareWire: Float
        let hatMain: Float
        let rimSecond: Float
        let rimMain: Float
        let clapBurst1: Float
        let clapBurst2: Float
        let clapBurst3: Float
        let clapTail: Float

        init(dt: Double) {
            self.leadHarm = Float(exp(-6.8 * dt))
            self.leadMain = Float(exp(-5.0 * dt))
            self.pianoSecond = Float(exp(-3.8 * dt))
            self.pianoTine = Float(exp(-24.0 * dt))
            self.pianoMain = Float(exp(-2.45 * dt))
            self.bassBody = Float(exp(-6.2 * dt))
            self.bassPluck = Float(exp(-18.0 * dt))
            self.bassMain = Float(exp(-3.6 * dt))
            self.padSustain = Float(exp(-1.35 * dt))
            self.kickSweep = Float(exp(-39.0 * dt))
            self.kickBody = Float(exp(-17.5 * dt))
            self.kickClick = Float(exp(-260.0 * dt))
            self.snareShell = Float(exp(-34.0 * dt))
            self.snareWire = Float(exp(-23.0 * dt))
            self.hatMain = Float(exp(-72.0 * dt))
            self.rimSecond = Float(exp(-48.0 * dt))
            self.rimMain = Float(exp(-38.0 * dt))
            self.clapBurst1 = Float(exp(-220.0 * dt))
            self.clapBurst2 = Float(exp(-210.0 * dt))
            self.clapBurst3 = Float(exp(-190.0 * dt))
            self.clapTail = Float(exp(-17.5 * dt))
        }
    }

    private struct VoiceSlot {
        var active: Bool = false
        var instrument: StudioInstrument = .lead
        var drumVoice: StudioDrumVoice = .kick
        var frequency: Double = 440.0
        var velocity: Float = 0.7
        var gainL: Float = 0.7
        var gainR: Float = 0.7
        var phase1: Double = 0.0
        var phase2: Double = 0.0
        var phaseInc1: Double = 0.0
        var phaseInc2: Double = 0.0
        var elapsedSeconds: Double = 0.0
        var durationSeconds: Double = 0.35
        var delayRemaining: Int = 0
        var prevNoise: Float = 0.0
        var fastFadeOut: Bool = false
        var fastFadeGain: Float = 1.0
        // Precomputed multiplicative envelope states & per-sample decay multipliers (zero exp() in render loop)
        var env1: Float = 1.0
        var env2: Float = 1.0
        var env3: Float = 1.0
        var env4: Float = 1.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0
    }

    private let sampleRate: Double
    private let invSampleRate: Double
    private let decayFactors: DecayFactors
    private let queueLock = OSAllocatedUnfairLock(initialState: PendingQueue())

    // Audio-thread exclusive fixed buffers (zero allocation during render)
    private var voices: [VoiceSlot]
    private var scratchEvents: [StudioSynthTriggerEvent]
    private var rngState: UInt32 = 0x5EED_CAFE

    init(sampleRate: Double) {
        let safeRate = sampleRate > 8_000 ? sampleRate : 44_100
        self.sampleRate = safeRate
        self.invSampleRate = 1.0 / safeRate
        self.decayFactors = DecayFactors(dt: 1.0 / safeRate)
        self.voices = Array(repeating: VoiceSlot(), count: 40)
        self.scratchEvents = []
        self.scratchEvents.reserveCapacity(Self.maxPendingEvents)
    }

    func enqueue(_ events: [StudioSynthTriggerEvent]) {
        guard !events.isEmpty else { return }
        queueLock.withLock { queue in
            let remaining = max(0, Self.maxPendingEvents - queue.events.count)
            if remaining > 0 {
                queue.events.append(contentsOf: events.prefix(remaining))
            }
        }
    }

    func requestClearAll() {
        queueLock.withLock { queue in
            queue.events.removeAll(keepingCapacity: true)
            queue.clearRequested = true
        }
    }

    @inline(__always)
    private static func nextNoise(_ rngState: inout UInt32) -> Float {
        rngState = rngState &* 1_664_525 &+ 1_013_904_223
        let normalized = Float(rngState >> 9) / Float(1 << 23)
        return (normalized * 2.0) - 1.0
    }

    private func spawnVoice(from event: StudioSynthTriggerEvent) {
        // Keep bass clean & punchy by smoothly damping any prior active bass voice over 12ms
        if event.instrument == .bass && event.delaySamples == 0 {
            for idx in 0..<voices.count where voices[idx].active && voices[idx].instrument == .bass {
                voices[idx].fastFadeOut = true
            }
        }

        // Find first free voice slot or steal the oldest sounding voice
        var targetIndex = -1
        var oldestRatio: Double = -1.0
        var oldestIndex = 0

        for idx in 0..<voices.count {
            if !voices[idx].active {
                targetIndex = idx
                break
            }
            let ratio = voices[idx].elapsedSeconds / max(voices[idx].durationSeconds, 0.05)
            if ratio > oldestRatio {
                oldestRatio = ratio
                oldestIndex = idx
            }
        }

        let slotIndex = targetIndex >= 0 ? targetIndex : oldestIndex

        let baseDuration: Double = {
            switch event.instrument {
            case .lead:
                return 0.38 * event.durationScale
            case .piano:
                return 0.96 * event.durationScale
            case .bass:
                return 0.44 * event.durationScale
            case .pad:
                return 1.55 * event.durationScale
            case .drums:
                switch event.drumVoice {
                case .kick: return 0.21
                case .snare: return 0.16
                case .hat: return 0.055
                case .rim: return 0.095
                case .clap: return 0.21
                }
            }
        }()

        // Equal-power stereo panning
        let clampedPan = min(max(event.pan, -1.0), 1.0)
        let angle = (Double(clampedPan) + 1.0) * (Double.pi * 0.25)

        let clampedFreq = max(28.0, min(event.frequency, 8_000.0))
        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let df = decayFactors

        var phaseInc1 = 0.0
        var phaseInc2 = 0.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0

        switch event.instrument {
        case .lead:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * (clampedFreq * 1.0022)
            decayMul1 = df.leadHarm
            decayMul2 = df.leadMain
        case .piano:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * 4.4
            decayMul1 = df.pianoSecond
            decayMul2 = df.pianoTine
            decayMul3 = df.pianoMain
        case .bass:
            phaseInc1 = twoPiDt * clampedFreq
            decayMul1 = df.bassBody
            decayMul2 = df.bassPluck
            decayMul3 = df.bassMain
        case .pad:
            phaseInc1 = twoPiDt * (clampedFreq * 0.9968)
            phaseInc2 = twoPiDt * (clampedFreq * 1.0032)
            decayMul1 = df.padSustain
        case .drums:
            switch event.drumVoice {
            case .kick:
                decayMul1 = df.kickSweep
                decayMul2 = df.kickBody
                decayMul3 = df.kickClick
            case .snare:
                phaseInc1 = twoPiDt * 190.0
                decayMul1 = df.snareShell
                decayMul2 = df.snareWire
            case .hat:
                phaseInc1 = twoPiDt * 6480.0
                phaseInc2 = twoPiDt * 9120.0
                decayMul1 = df.hatMain
            case .rim:
                phaseInc1 = twoPiDt * 680.0
                decayMul1 = df.rimSecond
                decayMul2 = df.rimMain
            case .clap:
                decayMul1 = df.clapBurst1
                decayMul2 = df.clapBurst2
                decayMul3 = df.clapBurst3
                decayMul4 = df.clapTail
            }
        }

        voices[slotIndex] = VoiceSlot(
            active: true,
            instrument: event.instrument,
            drumVoice: event.drumVoice,
            frequency: clampedFreq,
            velocity: min(max(event.velocity, 0.05), 1.0),
            gainL: Float(cos(angle)),
            gainR: Float(sin(angle)),
            phase1: 0.0,
            phase2: 0.0,
            phaseInc1: phaseInc1,
            phaseInc2: phaseInc2,
            elapsedSeconds: 0.0,
            durationSeconds: baseDuration,
            delayRemaining: max(0, event.delaySamples),
            prevNoise: 0.0,
            fastFadeOut: false,
            fastFadeGain: 1.0,
            env1: 1.0,
            env2: 1.0,
            env3: 1.0,
            env4: 1.0,
            decayMul1: decayMul1,
            decayMul2: decayMul2,
            decayMul3: decayMul3,
            decayMul4: decayMul4
        )
    }

    func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard !abl.isEmpty else { return }

        let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self)
        let rightPtr = abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil
        guard let outLBuf = leftPtr else { return }
        renderCore(frameCount: frameCount, outLBuf: outLBuf, rightPtr: rightPtr)
    }

    /// Pure-Swift offline stereo Float32 render path sharing the exact synthesis core as real-time CoreAudio.
    func renderOffline(frameCount: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        renderCore(frameCount: frameCount, outLBuf: left, rightPtr: right)
    }

    private func renderCore(
        frameCount: Int,
        outLBuf: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>?
    ) {
        drainPendingEventsIntoVoices()

        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let dt = invSampleRate
        let fastFadeStep = Float(dt / 0.012) // 12ms click-free bass damping

        voices.withUnsafeMutableBufferPointer { voiceBuf in
            let voiceCount = voiceBuf.count

            for frame in 0..<frameCount {
                var mixL: Float = 0.0
                var mixR: Float = 0.0

                for idx in 0..<voiceCount {
                    guard voiceBuf[idx].active else { continue }

                    if voiceBuf[idx].delayRemaining > 0 {
                        voiceBuf[idx].delayRemaining -= 1
                        continue
                    }

                    let t = voiceBuf[idx].elapsedSeconds
                    let dur = voiceBuf[idx].durationSeconds
                    if t >= dur {
                        voiceBuf[idx].active = false
                        continue
                    }

                    var (sampleL, sampleR) = Self.synthesizeVoiceFrame(
                        &voiceBuf[idx],
                        t: t,
                        dur: dur,
                        twoPiDt: twoPiDt,
                        rngState: &rngState
                    )

                    if voiceBuf[idx].fastFadeOut {
                        voiceBuf[idx].fastFadeGain -= fastFadeStep
                        if voiceBuf[idx].fastFadeGain <= 0.0 {
                            voiceBuf[idx].active = false
                            continue
                        }
                        sampleL *= voiceBuf[idx].fastFadeGain
                        sampleR *= voiceBuf[idx].fastFadeGain
                    }

                    mixL += sampleL
                    mixR += sampleR
                    voiceBuf[idx].elapsedSeconds = t + dt
                }

                // Warm soft-clipping master bus limiter (mathematically guarantees zero digital clipping)
                let outL = tanhf(mixL * 0.92) * 0.82
                let outR = tanhf(mixR * 0.92) * 0.82

                if let outRBuf = rightPtr {
                    outLBuf[frame] = outL
                    outRBuf[frame] = outR
                } else {
                    outLBuf[frame] = (outL + outR) * 0.5
                }
            }
        }
    }

    @inline(__always)
    private func drainPendingEventsIntoVoices() {
        // 1. Non-blocking drain of pending trigger queue (zero priority inversion & zero heap allocation on CoreAudio RT thread)
        scratchEvents.removeAll(keepingCapacity: true)
        let drainedClear: Bool? = queueLock.withLockIfAvailable { queue -> Bool in
            let cleared = queue.clearRequested
            queue.clearRequested = false
            if !queue.events.isEmpty {
                let copyCount = min(queue.events.count, Self.maxPendingEvents)
                for idx in 0..<copyCount {
                    self.scratchEvents.append(queue.events[idx])
                }
                queue.events.removeAll(keepingCapacity: true)
            }
            return cleared
        }

        if drainedClear == true {
            for idx in 0..<voices.count {
                voices[idx].active = false
            }
        }
        for idx in 0..<scratchEvents.count {
            spawnVoice(from: scratchEvents[idx])
        }
    }

    @inline(__always)
    private static func synthesizeVoiceFrame(
        _ voice: inout VoiceSlot,
        t: Double,
        dur: Double,
        twoPiDt: Double,
        rngState: inout UInt32
    ) -> (Float, Float) {
        switch voice.instrument {
        case .lead:
            return renderLeadFrame(&voice, t: t, dur: dur)
        case .piano:
            return renderPianoFrame(&voice, t: t, dur: dur)
        case .bass:
            return renderBassFrame(&voice, t: t, dur: dur)
        case .pad:
            return renderPadFrame(&voice, t: t, dur: dur)
        case .drums:
            return renderDrumsFrame(&voice, t: t, dur: dur, twoPiDt: twoPiDt, rngState: &rngState)
        }
    }

    @inline(__always)
    private static func renderLeadFrame(_ voice: inout VoiceSlot, t: Double, dur: Double) -> (Float, Float) {
        voice.phase1 += voice.phaseInc1
        voice.phase2 += voice.phaseInc2
        let p1 = voice.phase1
        let p2 = voice.phase2
        let harmEnv = voice.env1
        let decay = voice.env2
        voice.env1 = harmEnv * voice.decayMul1
        voice.env2 = decay * voice.decayMul2
        let w1 = Float(sin(p1))
            + 0.34 * Float(sin(2.0 * p1)) * harmEnv
            + 0.16 * Float(sin(3.0 * p1)) * harmEnv
            + 0.06 * Float(sin(4.0 * p1)) * harmEnv
        let w2 = Float(sin(p2)) + 0.22 * Float(sin(2.0 * p2)) * harmEnv
        let attack = Float(min(1.0, t / 0.006))
        let tail = Float(min(1.0, (dur - t) / 0.035))
        let mono = (w1 * 0.65 + w2 * 0.35) * attack * decay * tail * voice.velocity * 0.27
        return (mono * voice.gainL, mono * voice.gainR)
    }

    @inline(__always)
    private static func renderPianoFrame(_ voice: inout VoiceSlot, t: Double, dur: Double) -> (Float, Float) {
        voice.phase1 += voice.phaseInc1
        let p = voice.phase1
        let tremPhase = voice.phase2
        voice.phase2 = tremPhase + voice.phaseInc2
        let secondEnv = voice.env1
        let tineEnv = voice.env2
        let decay = voice.env3
        voice.env1 = secondEnv * voice.decayMul1
        voice.env2 = tineEnv * voice.decayMul2
        voice.env3 = decay * voice.decayMul3
        let fundamental = Float(sin(p)) * 0.80
        let second = Float(sin(2.0 * p)) * secondEnv * 0.22
        let tine = (Float(sin(4.0 * p)) * 0.14 + Float(sin(7.0 * p)) * 0.06) * tineEnv
        let tremolo = 1.0 + 0.045 * Float(sin(tremPhase))
        let attack = Float(min(1.0, t / 0.004))
        let tail = Float(min(1.0, (dur - t) / 0.065))
        let mono = (fundamental + second + tine) * tremolo * attack * decay * tail * voice.velocity * 0.23
        return (mono * voice.gainL, mono * voice.gainR)
    }

    @inline(__always)
    private static func renderBassFrame(_ voice: inout VoiceSlot, t: Double, dur: Double) -> (Float, Float) {
        voice.phase1 += voice.phaseInc1
        let p = voice.phase1
        let bodyEnv = voice.env1
        let pluckEnv = voice.env2
        let decay = voice.env3
        voice.env1 = bodyEnv * voice.decayMul1
        voice.env2 = pluckEnv * voice.decayMul2
        voice.env3 = decay * voice.decayMul3
        let sub = Float(sin(p)) * 0.72
        let body = Float(sin(2.0 * p)) * bodyEnv * 0.28
        let pluck = Float(sin(3.0 * p)) * pluckEnv * 0.11
        let attack = Float(min(1.0, t / 0.005))
        let tail = Float(min(1.0, (dur - t) / 0.030))
        let mono = (sub + body + pluck) * attack * decay * tail * voice.velocity * 0.40
        return (mono * voice.gainL, mono * voice.gainR)
    }

    @inline(__always)
    private static func renderPadFrame(_ voice: inout VoiceSlot, t: Double, dur: Double) -> (Float, Float) {
        voice.phase1 += voice.phaseInc1
        voice.phase2 += voice.phaseInc2
        let p1 = voice.phase1
        let p2 = voice.phase2
        let rawAtk = Float(min(1.0, t / 0.22))
        let attack = rawAtk * rawAtk
        let sustainDecay = voice.env1
        if t >= 0.24 {
            voice.env1 = sustainDecay * voice.decayMul1
        }
        let tail = Float(min(1.0, (dur - t) / 0.22))
        let env = attack * sustainDecay * tail * voice.velocity * 0.165
        let shimmer1 = Float(sin(p1)) + 0.12 * Float(sin(1.5 * p1)) + 0.14 * Float(sin(2.0 * p1))
        let shimmer2 = Float(sin(p2)) + 0.12 * Float(sin(1.5 * p2)) + 0.14 * Float(sin(2.0 * p2))
        return ((shimmer1 * 0.74 + shimmer2 * 0.26) * env, (shimmer1 * 0.26 + shimmer2 * 0.74) * env)
    }

    @inline(__always)
    private static func renderDrumsFrame(
        _ voice: inout VoiceSlot,
        t: Double,
        dur: Double,
        twoPiDt: Double,
        rngState: inout UInt32
    ) -> (Float, Float) {
        let n = nextNoise(&rngState)
        let prevN = voice.prevNoise
        voice.prevNoise = n
        let attack = Float(min(1.0, t / 0.0018))
        let tail = Float(min(1.0, (dur - t) / 0.015))
        let mono: Float

        switch voice.drumVoice {
        case .kick:
            let sweepEnv = voice.env1
            let bodyEnv = voice.env2
            let clickEnv = voice.env3
            voice.env1 = sweepEnv * voice.decayMul1
            voice.env2 = bodyEnv * voice.decayMul2
            voice.env3 = clickEnv * voice.decayMul3
            let sweepFreq = 48.0 + 112.0 * Double(sweepEnv)
            voice.phase1 += twoPiDt * sweepFreq
            let body = Float(sin(voice.phase1)) * bodyEnv
            let click = clickEnv * 0.14
            mono = (body + click) * attack * tail * voice.velocity * 0.62

        case .snare:
            let p1 = voice.phase1
            voice.phase1 = p1 + voice.phaseInc1
            let shellEnv = voice.env1
            let wireEnv = voice.env2
            voice.env1 = shellEnv * voice.decayMul1
            voice.env2 = wireEnv * voice.decayMul2
            let shell = Float(sin(p1)) * shellEnv * 0.34
            let wireNoise = (n - prevN * 0.32) * wireEnv * 0.44
            mono = (shell + wireNoise) * attack * tail * voice.velocity * 0.50

        case .hat:
            let p1 = voice.phase1
            let p2 = voice.phase2
            voice.phase1 = p1 + voice.phaseInc1
            voice.phase2 = p2 + voice.phaseInc2
            let hatEnv = voice.env1
            voice.env1 = hatEnv * voice.decayMul1
            let hpNoise = (n - prevN * 0.84) * 0.28
            let metallic = Float(sin(p1)) * 0.10 + Float(sin(p2)) * 0.06
            mono = (hpNoise + metallic) * hatEnv * attack * tail * voice.velocity * 0.38

        case .rim:
            let p1 = voice.phase1
            voice.phase1 = p1 + voice.phaseInc1
            let f2Env = voice.env1
            let mainEnv = voice.env2
            voice.env1 = f2Env * voice.decayMul1
            voice.env2 = mainEnv * voice.decayMul2
            let f1 = Float(sin(p1))
            let f2 = Float(sin(2.0 * p1)) * f2Env * 0.30
            mono = (f1 + f2) * mainEnv * attack * tail * voice.velocity * 0.40

        case .clap:
            let burst1: Float
            if t < 0.009 {
                burst1 = voice.env1
                voice.env1 = burst1 * voice.decayMul1
            } else {
                burst1 = 0.0
            }
            let burst2: Float
            if t >= 0.011 && t < 0.020 {
                let e2 = voice.env2
                voice.env2 = e2 * voice.decayMul2
                burst2 = e2 * 0.90
            } else {
                burst2 = 0.0
            }
            let burst3: Float
            if t >= 0.022 && t < 0.032 {
                let e3 = voice.env3
                voice.env3 = e3 * voice.decayMul3
                burst3 = e3 * 0.95
            } else {
                burst3 = 0.0
            }
            let reverbTail: Float
            if t >= 0.022 {
                let e4 = voice.env4
                voice.env4 = e4 * voice.decayMul4
                reverbTail = e4 * 0.62
            } else {
                reverbTail = 0.0
            }
            let bpNoise = (n - prevN * 0.45)
            let env = max(max(burst1, burst2), max(burst3, reverbTail))
            mono = bpNoise * env * tail * voice.velocity * 0.48
        }

        return (mono * voice.gainL, mono * voice.gainR)
    }
}

/// Safe, zero-external-file polyphonic 5-instrument synthesizer (`AVAudioEngine` + `AVAudioSourceNode`).
/// Strictly STOPPED by default (0% idle CPU), starts lazily off-main-actor on a dedicated serial audio queue
/// only on user Play or note audition, auto-releases after audition silence, and tears down cleanly on
/// disappear / background / workspace switch.
@MainActor
internal final class StudioSongSynthEngine {
    /// Accessed exclusively on `audioQueue`.
    private final class SynthCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var sourceNode: AVAudioSourceNode?
        var dspState: StudioSongDSPState?
        var isRunning: Bool = false
    }

    private let audioQueue = DispatchQueue(label: "com.haskelllearning.audio.songsynth", qos: .userInitiated)
    private let core = SynthCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private let activeDSPLock = OSAllocatedUnfairLock<StudioSongDSPState?>(initialState: nil)
    private let sampleRateLock = OSAllocatedUnfairLock<Double>(initialState: 44_100)
    private var isDesiredActive: Bool = false
    private var auditionAutoStopTask: Task<Void, Never>?

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()
        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }

    var sampleRate: Double {
        sampleRateLock.withLock { $0 }
    }

    func prepareAndStartIfPossible() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        guard !isDesiredActive else { return }
        isDesiredActive = true
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }

        let coreRef = core
        let genLock = generationLock
        let dspLock = activeDSPLock
        let rateLock = sampleRateLock

        audioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }
            guard !coreRef.isRunning else { return }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            } catch {
                // Gracefully degrade on Simulator or restricted routes without stalling UI
            }

            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            let hwRate = newEngine.outputNode.outputFormat(forBus: 0).sampleRate
            let resolvedRate = hwRate > 8_000 ? hwRate : 44_100
            guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2) else {
                return
            }

            let newDSP = StudioSongDSPState(sampleRate: resolvedRate)
            let newSource = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
                newDSP.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
                return noErr
            }

            newEngine.attach(newSource)
            newEngine.connect(newSource, to: newEngine.mainMixerNode, format: stereoFormat)
            newEngine.mainMixerNode.outputVolume = 0.78

            do {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                newEngine.prepare()
                try newEngine.start()
                // Guard against a stop/background race that arrived while AVAudioEngine.start() ran
                guard genLock.withLock({ $0 }) == startGen else {
                    newDSP.requestClearAll()
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                coreRef.engine = newEngine
                coreRef.sourceNode = newSource
                coreRef.dspState = newDSP
                coreRef.isRunning = true
                rateLock.withLock { $0 = resolvedRate }
                dspLock.withLock { $0 = newDSP }
            } catch {
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.sourceNode = nil
                coreRef.dspState = nil
                coreRef.isRunning = false
                dspLock.withLock { $0 = nil }
            }
        }
    }

    func trigger(_ events: [StudioSynthTriggerEvent]) {
        guard isDesiredActive, !events.isEmpty else { return }
        if let dsp = activeDSPLock.withLock({ $0 }) {
            dsp.enqueue(events)
            return
        }
        // Cold-start path: serialize immediately behind in-flight audioQueue engine start so beat 0 plays cleanly
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock
        audioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen, coreRef.isRunning else { return }
            coreRef.dspState?.enqueue(events)
        }
    }

    /// Plays a gentle instant preview note when the user paints on the sequencer while paused,
    /// then automatically tears down `AVAudioEngine` after 1.8s of silence to preserve 0% idle CPU.
    func audition(_ event: StudioSynthTriggerEvent, keepAliveForPlayback: Bool) {
        if !isDesiredActive {
            prepareAndStartIfPossible()
        }
        trigger([event])

        if !keepAliveForPlayback {
            auditionAutoStopTask?.cancel()
            auditionAutoStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                guard !Task.isCancelled else { return }
                self?.stopAndRelease()
            }
        }
    }

    func stopAndRelease() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        isDesiredActive = false
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()

        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }
}

/// Snapshot of current song composition synced into `SongPlaybackClock` without triggering view invalidations.
internal struct StudioPlaybackSnapshot: Sendable {
    var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    var scale: StudioMusicalScale = .dMinorPentatonic
    var bpm: Int = 104
    var mutedInstruments: Set<StudioInstrument> = []
    var soloedInstruments: Set<StudioInstrument> = []
    var activeTransforms: [StudioSongTransform] = []
    var loopSingleBar: Bool = false
    var focusedBarIndex: Int = 0

    func isAudible(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    var hasSwing: Bool { activeTransforms.contains(.swing) }
    var hasEvery2Rev: Bool { activeTransforms.contains(.every2Rev) }
    var hasArp: Bool { activeTransforms.contains(.arp) }
    var hasHalfTime: Bool { activeTransforms.contains(.halfTime) }
    var transposeSemitones: Int { activeTransforms.contains(.transposePlus2) ? 2 : 0 }
}

/// Isolated 120fps playback clock observed ONLY by `SongPlayheadCanvas`, `SongPlayTransportButton`,
/// `SongPlaybackReadoutBadge`, and `SongBarPlayingBeacon` — guarantees ZERO scrolling or parent view invalidation!
@MainActor
@Observable
internal final class SongPlaybackClock {
    var isPlaying: Bool = false
    var currentBar: Int = 0
    var currentStep: Int = 0
    var activeDisplayStep: Int = 0
    var stepPulseCount: Int = 0

    @ObservationIgnored private var playbackTask: Task<Void, Never>?
    @ObservationIgnored private let synthEngine = StudioSongSynthEngine()
    @ObservationIgnored private var snapshot = StudioPlaybackSnapshot()

    func sync(_ newSnapshot: StudioPlaybackSnapshot) {
        self.snapshot = newSnapshot
    }

    func auditionCell(instrument: StudioInstrument, rowValue: Int) {
        let transpose = snapshot.transposeSemitones
        let event: StudioSynthTriggerEvent
        if instrument == .drums {
            let voice = StudioDrumVoice(rawValue: rowValue) ?? .kick
            event = StudioSynthTriggerEvent(
                instrument: .drums,
                frequency: 0,
                drumVoice: voice,
                velocity: 0.72,
                pan: Self.drumPan(for: voice),
                durationScale: 1.0,
                delaySamples: 0
            )
        } else {
            let midi = snapshot.scale.midiNote(forDegree: rowValue, instrument: instrument, transposeSemitones: transpose)
            let freq = StudioMusicalScale.frequency(forMidi: midi)
            event = StudioSynthTriggerEvent(
                instrument: instrument,
                frequency: freq,
                drumVoice: .kick,
                velocity: 0.78,
                pan: Self.melodicPan(for: instrument, degree: rowValue),
                durationScale: snapshot.hasHalfTime ? 1.35 : 1.0,
                delaySamples: 0
            )
        }
        synthEngine.audition(event, keepAliveForPlayback: isPlaying)
    }

    func start(fromBar startBar: Int) {
        stop()
        synthEngine.prepareAndStartIfPossible()
        let clampedBar = min(max(startBar, 0), 3)
        currentBar = clampedBar
        currentStep = 0
        activeDisplayStep = StudioPureEvaluator.sourceStepIndex(
            playbackStep: 0,
            barIndex: clampedBar,
            every2Rev: snapshot.hasEvery2Rev
        )
        isPlaying = true

        playbackTask = Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            var nextTick = clock.now
            var barCursor = clampedBar
            var stepCursor = 0

            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let cfg = self.snapshot

                if cfg.loopSingleBar {
                    barCursor = min(max(cfg.focusedBarIndex, 0), 3)
                }

                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barCursor,
                    every2Rev: cfg.hasEvery2Rev
                )

                self.currentBar = barCursor
                self.currentStep = stepCursor
                self.activeDisplayStep = sourceStep
                self.stepPulseCount &+= 1

                let events = Self.collectEvents(
                    forBar: barCursor,
                    sourceStep: sourceStep,
                    config: cfg,
                    sampleRate: self.synthEngine.sampleRate
                )
                self.synthEngine.trigger(events)

                let baseStepSeconds = 60.0 / Double(max(cfg.bpm, 60)) / 4.0
                let tempoMultiplier = cfg.hasHalfTime ? 2.0 : 1.0
                let swingFactor: Double = cfg.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let stepDuration = baseStepSeconds * tempoMultiplier * swingFactor

                nextTick += .seconds(stepDuration)
                try? await Task.sleep(until: nextTick, clock: clock)
                guard !Task.isCancelled else { break }

                stepCursor += 1
                if stepCursor >= 16 {
                    stepCursor = 0
                    if !self.snapshot.loopSingleBar {
                        barCursor = (barCursor + 1) % 4
                    }
                }
            }
        }
    }

    func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
        synthEngine.stopAndRelease()
    }

    nonisolated private static func melodicPan(for instrument: StudioInstrument, degree: Int) -> Float {
        switch instrument {
        case .lead:
            return 0.12
        case .piano:
            // Subtle natural stereo piano keybed spread
            return Float(-0.22 + (Double(degree) / 7.0) * 0.34)
        case .bass:
            return 0.0
        case .pad:
            return 0.0
        case .drums:
            return 0.0
        }
    }

    nonisolated private static func drumPan(for voice: StudioDrumVoice) -> Float {
        switch voice {
        case .kick: return 0.0
        case .snare: return -0.04
        case .hat: return 0.18
        case .rim: return -0.16
        case .clap: return 0.12
        }
    }

    nonisolated internal static func collectEvents(
        forBar barIndex: Int,
        sourceStep: Int,
        config: StudioPlaybackSnapshot,
        sampleRate: Double
    ) -> [StudioSynthTriggerEvent] {
        guard config.bars.indices.contains(barIndex) else { return [] }
        let bar = config.bars[barIndex]
        let durationScale = config.hasHalfTime ? 1.45 : 1.0
        let transpose = config.transposeSemitones
        var events: [StudioSynthTriggerEvent] = []
        events.reserveCapacity(12)

        for instrument in StudioInstrument.allCases {
            guard config.isAudible(instrument) else { continue }
            let rawPattern = bar[instrument]

            if instrument == .drums {
                let voices = rawPattern.steps[sourceStep]
                for rawVoice in voices {
                    guard let drum = StudioDrumVoice(rawValue: rawVoice) else { continue }
                    let accentVel: Float = (sourceStep % 4 == 0) ? 0.88 : 0.72
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: .drums,
                            frequency: 0,
                            drumVoice: drum,
                            velocity: accentVel,
                            pan: drumPan(for: drum),
                            durationScale: 1.0,
                            delaySamples: 0
                        )
                    )
                }
            } else {
                let eval = StudioPureEvaluator.evaluateArp(
                    pattern: rawPattern,
                    instrument: instrument,
                    arpEnabled: config.hasArp
                )
                let combined = eval.primary[sourceStep].union(eval.arpEchoes[sourceStep]).sorted()
                guard !combined.isEmpty else { continue }

                // Gentle polyphonic gain compensation so 4-note chords never overpower solo notes
                let polyScale: Float = combined.count > 1
                    ? (1.0 / sqrt(Float(combined.count) * 0.72))
                    : 1.0
                let baseVelocity: Float = (instrument == .pad) ? 0.74 : 0.84

                for (chordIdx, degree) in combined.enumerated() {
                    let midi = config.scale.midiNote(
                        forDegree: degree,
                        instrument: instrument,
                        transposeSemitones: transpose
                    )
                    let freq = StudioMusicalScale.frequency(forMidi: midi)
                    // Micro-harp roll on simultaneous chord tones when arp is active
                    let microDelay = (config.hasArp && combined.count > 1)
                        ? Int(sampleRate * 0.028 * Double(chordIdx))
                        : 0
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: instrument,
                            frequency: freq,
                            drumVoice: .kick,
                            velocity: min(1.0, baseVelocity * polyScale),
                            pan: melodicPan(for: instrument, degree: degree),
                            durationScale: durationScale,
                            delaySamples: microDelay
                        )
                    )
                }
            }
        }
        return events
    }
}


// MARK: - Pure-Swift Offline 44.1kHz 16-Bit Stereo PCM WAV Renderer & Share Sheet

internal enum StrudelOfflineWAVRenderer {
    static let sampleRate: Int = 44_100
    static let channels: Int = 2
    static let bitsPerSample: Int = 16

    /// Renders a complete 4-bar composition off-main-thread into a standard 44.1kHz 16-bit stereo PCM `.wav`
    /// inside `NSTemporaryDirectory()`, honoring BPM, scale, mute/solo, swing, halfTime, arp, every2Rev, and transpose.
    static func render4BarWAV(snapshot: StudioPlaybackSnapshot, titleSlug: String) throws -> URL {
        let rate = Double(sampleRate)
        let dsp = StudioSongDSPState(sampleRate: rate)

        let baseStepSeconds = 60.0 / Double(max(snapshot.bpm, 60)) / 4.0
        let tempoMultiplier = snapshot.hasHalfTime ? 2.0 : 1.0

        // Precompute exact per-step frame counts across all 4 bars (64 steps) + 1.5s decay tail
        var stepFrameCounts: [Int] = []
        stepFrameCounts.reserveCapacity(64)
        var totalFrames = 0
        for barIdx in 0..<4 {
            _ = barIdx
            for stepCursor in 0..<16 {
                let swingFactor: Double = snapshot.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let frames = max(1, Int((baseStepSeconds * tempoMultiplier * swingFactor * rate).rounded()))
                stepFrameCounts.append(frames)
                totalFrames += frames
            }
        }
        let tailFrames = Int(1.5 * rate)
        totalFrames += tailFrames

        // Allocate stereo Float32 scratch chunk and interleaved Int16 PCM payload
        let maxChunk = max(stepFrameCounts.max() ?? 4096, 4096)
        var leftChunk = [Float](repeating: 0, count: maxChunk)
        var rightChunk = [Float](repeating: 0, count: maxChunk)

        let dataByteCount = totalFrames * channels * (bitsPerSample / 8)
        var wavData = Data(capacity: 44 + dataByteCount)

        // Write standard 44-byte RIFF / WAVE PCM header (little-endian)
        func appendASCII(_ s: String) {
            wavData.append(contentsOf: s.utf8)
        }
        func appendUInt32LE(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32LE(UInt32(36 + dataByteCount))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32LE(16) // PCM fmt chunk size
        appendUInt16LE(1)  // AudioFormat = 1 (Linear PCM)
        appendUInt16LE(UInt16(channels))
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(UInt32(sampleRate * channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(bitsPerSample))
        appendASCII("data")
        appendUInt32LE(UInt32(dataByteCount))

        var pcmScratch = [Int16](repeating: 0, count: maxChunk * 2)

        func renderAndAppend(frames: Int) {
            var remaining = frames
            while remaining > 0 {
                let count = min(remaining, maxChunk)
                leftChunk.withUnsafeMutableBufferPointer { lBuf in
                    rightChunk.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: count, left: lPtr, right: rPtr)
                    }
                }
                for i in 0..<count {
                    let clL = max(-1.0, min(1.0, leftChunk[i]))
                    let clR = max(-1.0, min(1.0, rightChunk[i]))
                    pcmScratch[i * 2] = Int16((clL * 32767.0).rounded()).littleEndian
                    pcmScratch[i * 2 + 1] = Int16((clR * 32767.0).rounded()).littleEndian
                }
                pcmScratch.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        wavData.append(base.assumingMemoryBound(to: UInt8.self), count: count * 4)
                    }
                }
                remaining -= count
            }
        }

        // Render all 4 bars (64 steps)
        var stepCounter = 0
        for barIdx in 0..<4 {
            for stepCursor in 0..<16 {
                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barIdx,
                    every2Rev: snapshot.hasEvery2Rev
                )
                let events = SongPlaybackClock.collectEvents(
                    forBar: barIdx,
                    sourceStep: sourceStep,
                    config: snapshot,
                    sampleRate: rate
                )
                if !events.isEmpty {
                    dsp.enqueue(events)
                }
                renderAndAppend(frames: stepFrameCounts[stepCounter])
                stepCounter += 1
            }
        }
        // Natural decay tail
        renderAndAppend(frames: tailFrames)

        let safeSlug = titleSlug.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        let fileName = "strudel_\(safeSlug.isEmpty ? "track" : safeSlug)_\(snapshot.bpm)bpm.wav"
        let outURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(fileName)
        try wavData.write(to: outURL, options: .atomic)
        return outURL
    }
}

