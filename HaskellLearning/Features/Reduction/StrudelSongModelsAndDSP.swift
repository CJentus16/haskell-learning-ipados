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

/// Thread-safe, zero-allocation, lock-free RT DSP voice mixer invoked on `AURemoteIO::IOThread`.
/// - Voice-outer / frame-inner synthesis with a static 2048-entry `Float` sine wavetable LUT
///   (8x-15x faster than frame-outer `Double` `sin()`, <0.4ms per 512 frames even in `-Onone`).
/// - Lock-free SPSC ring buffer (zero `OSAllocatedUnfairLock`, zero Swift `Array`, zero ARC on RT thread).
/// - Bulletproof `AudioBufferList` guards (mono, interleaved stereo, non-interleaved stereo, extra channels, `isSilence`).
/// - 48-slot voice pool with quietest/fading-slot stealing, 10ms click-free master fade-out, and `NaN`/`Inf`/`[-0.98, 0.98]` firewall.
internal final class StudioSongDSPState: @unchecked Sendable {
    private static let ringCapacity = 256
    private static let ringMask = 255
    private static let voicePoolSize = 48
    private static let scratchCapacity = 4096

    /// Static 2048-entry `Float` sine wavetable (+1 wrap guard element = 8.2 KB, L1-cache resident).
    /// Wrapping voice phases modulo `4096.0` (2 cycles) ensures `1x, 1.5x, 2x, 3x, 4x, 7x` harmonics
    /// all wrap with zero phase discontinuity!
    private enum SineLUT {
        static let size = 2048
        static let mask = 2047
        static let wrapPeriod: Float = 4096.0

        static let table: UnsafePointer<Float> = {
            let ptr = UnsafeMutablePointer<Float>.allocate(capacity: size + 1)
            let twoPiOverN = (2.0 * Double.pi) / Double(size)
            for i in 0..<size {
                ptr[i] = Float(sin(Double(i) * twoPiOverN))
            }
            ptr[size] = 0.0
            return UnsafePointer(ptr)
        }()

        @inline(__always)
        static func sample(_ tablePhase: Float, table: UnsafePointer<Float>) -> Float {
            let floored = Int(tablePhase)
            let frac = tablePhase - Float(floored)
            let idx = floored & mask
            let s0 = table[idx]
            return s0 + frac * (table[idx &+ 1] - s0)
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
        var velocity: Float = 0.7
        var gainL: Float = 0.7
        var gainR: Float = 0.7
        // Normalized sine-table phase in [0, 4096) (2048 units = 1 full cycle)
        var phase1: Float = 0.0
        var phase2: Float = 0.0
        var phaseInc1: Float = 0.0
        var phaseInc2: Float = 0.0
        var elapsedSamples: Int = 0
        var durationSamples: Int = 1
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
    private let dtFloat: Float
    private let tableSamplesPerHz: Float
    private let decayFactors: DecayFactors

    // Producer-only serialization lock (NEVER touched by the CoreAudio RT consumer thread!)
    private let producerLock = OSAllocatedUnfairLock()

    // Lock-free SPSC ring buffer & atomic control flags
    private let ringBuffer: UnsafeMutablePointer<StudioSynthTriggerEvent>
    private let writeIndexPtr: UnsafeMutablePointer<Int32>
    private let readIndexPtr: UnsafeMutablePointer<Int32>
    private let clearFlagPtr: UnsafeMutablePointer<Int32>
    private let fadeOutFlagPtr: UnsafeMutablePointer<Int32>

    // Audio-thread exclusive fixed raw buffers (zero Swift Array / CoW / ARC during render)
    private let voices: UnsafeMutablePointer<VoiceSlot>
    private let scratchL: UnsafeMutablePointer<Float>
    private let scratchR: UnsafeMutablePointer<Float>
    private var rngState: UInt32 = 0x5EED_CAFE
    private var masterFadeOutActive: Bool = false
    private var masterFadeGain: Float = 1.0

    init(sampleRate: Double) {
        let safeRate = (sampleRate.isFinite && sampleRate > 8_000) ? sampleRate : 48_000
        self.sampleRate = safeRate
        self.invSampleRate = 1.0 / safeRate
        self.dtFloat = Float(1.0 / safeRate)
        self.tableSamplesPerHz = Float(Double(SineLUT.size) / safeRate)
        self.decayFactors = DecayFactors(dt: 1.0 / safeRate)

        let dummyEvent = StudioSynthTriggerEvent(
            instrument: .lead,
            frequency: 440.0,
            drumVoice: .kick,
            velocity: 0.0,
            pan: 0.0,
            durationScale: 1.0,
            delaySamples: 0
        )
        self.ringBuffer = UnsafeMutablePointer<StudioSynthTriggerEvent>.allocate(capacity: Self.ringCapacity)
        self.ringBuffer.initialize(repeating: dummyEvent, count: Self.ringCapacity)

        self.writeIndexPtr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        self.writeIndexPtr.initialize(to: 0)
        self.readIndexPtr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        self.readIndexPtr.initialize(to: 0)
        self.clearFlagPtr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        self.clearFlagPtr.initialize(to: 0)
        self.fadeOutFlagPtr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        self.fadeOutFlagPtr.initialize(to: 0)

        self.voices = UnsafeMutablePointer<VoiceSlot>.allocate(capacity: Self.voicePoolSize)
        self.voices.initialize(repeating: VoiceSlot(), count: Self.voicePoolSize)

        self.scratchL = UnsafeMutablePointer<Float>.allocate(capacity: Self.scratchCapacity)
        self.scratchL.initialize(repeating: 0.0, count: Self.scratchCapacity)
        self.scratchR = UnsafeMutablePointer<Float>.allocate(capacity: Self.scratchCapacity)
        self.scratchR.initialize(repeating: 0.0, count: Self.scratchCapacity)

        // Ensure static sine LUT is eagerly materialized off the RT thread
        _ = SineLUT.table
    }

    deinit {
        ringBuffer.deinitialize(count: Self.ringCapacity)
        ringBuffer.deallocate()
        writeIndexPtr.deinitialize(count: 1)
        writeIndexPtr.deallocate()
        readIndexPtr.deinitialize(count: 1)
        readIndexPtr.deallocate()
        clearFlagPtr.deinitialize(count: 1)
        clearFlagPtr.deallocate()
        fadeOutFlagPtr.deinitialize(count: 1)
        fadeOutFlagPtr.deallocate()
        voices.deinitialize(count: Self.voicePoolSize)
        voices.deallocate()
        scratchL.deinitialize(count: Self.scratchCapacity)
        scratchL.deallocate()
        scratchR.deinitialize(count: Self.scratchCapacity)
        scratchR.deallocate()
    }

    func enqueue(_ events: [StudioSynthTriggerEvent]) {
        guard !events.isEmpty else { return }
        producerLock.withLock {
            let w = writeIndexPtr.pointee
            let r = OSAtomicAdd32Barrier(0, readIndexPtr)
            let used = Int(w &- r)
            let available = max(0, Self.ringCapacity - used)
            let count = min(events.count, available)
            guard count > 0 else { return }
            for i in 0..<count {
                ringBuffer[Int(w &+ Int32(i)) & Self.ringMask] = events[i]
            }
            OSMemoryBarrier()
            _ = OSAtomicAdd32Barrier(Int32(count), writeIndexPtr)
        }
    }

    /// Triggers a smooth 10ms master fade-out ramp on the audio thread before stopping the engine (zero stop click).
    func requestFadeOutAndClear() {
        _ = OSAtomicCompareAndSwap32Barrier(0, 1, fadeOutFlagPtr)
    }

    /// Immediately clears all voices and queued triggers on the next RT callback.
    func requestClearAll() {
        _ = OSAtomicCompareAndSwap32Barrier(0, 1, clearFlagPtr)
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
            for idx in 0..<Self.voicePoolSize where voices[idx].active && voices[idx].instrument == .bass {
                voices[idx].fastFadeOut = true
            }
        }

        // Find first free voice slot; otherwise steal the quietest fading slot, else quietest/most-decayed slot
        var freeIndex = -1
        var bestFadingIndex = -1
        var lowestFadeGain: Float = 2.0
        var quietestIndex = 0
        var lowestScore: Float = Float.greatestFiniteMagnitude

        for idx in 0..<Self.voicePoolSize {
            let v = voices[idx]
            if !v.active {
                freeIndex = idx
                break
            }
            if v.fastFadeOut && v.fastFadeGain < lowestFadeGain {
                lowestFadeGain = v.fastFadeGain
                bestFadingIndex = idx
            }
            let progress = Float(v.elapsedSamples) / Float(max(v.durationSamples, 1))
            let envPeak = max(max(v.env1, v.env2), v.env3)
            let score = v.velocity * envPeak * max(0.05, 1.0 - progress)
            if score < lowestScore {
                lowestScore = score
                quietestIndex = idx
            }
        }

        let slotIndex = freeIndex >= 0 ? freeIndex : (bestFadingIndex >= 0 ? bestFadingIndex : quietestIndex)

        let safeDurationScale = (event.durationScale.isFinite && event.durationScale > 0.1)
            ? min(event.durationScale, 4.0)
            : 1.0

        let baseDuration: Double = {
            switch event.instrument {
            case .lead:
                return 0.38 * safeDurationScale
            case .piano:
                return 0.96 * safeDurationScale
            case .bass:
                return 0.44 * safeDurationScale
            case .pad:
                return 1.55 * safeDurationScale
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
        let safePan = event.pan.isFinite ? min(max(event.pan, -1.0), 1.0) : 0.0
        let angle = (Double(safePan) + 1.0) * (Double.pi * 0.25)

        let rawFreq = event.frequency.isFinite ? event.frequency : 440.0
        let clampedFreq = Float(max(28.0, min(rawFreq, 8_000.0)))
        let safeVel = event.velocity.isFinite ? min(max(event.velocity, 0.05), 1.0) : 0.7
        let df = decayFactors

        var phaseInc1: Float = 0.0
        var phaseInc2: Float = 0.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0

        switch event.instrument {
        case .lead:
            phaseInc1 = clampedFreq * tableSamplesPerHz
            phaseInc2 = (clampedFreq * 1.0022) * tableSamplesPerHz
            decayMul1 = df.leadHarm
            decayMul2 = df.leadMain
        case .piano:
            phaseInc1 = clampedFreq * tableSamplesPerHz
            phaseInc2 = 4.4 * tableSamplesPerHz
            decayMul1 = df.pianoSecond
            decayMul2 = df.pianoTine
            decayMul3 = df.pianoMain
        case .bass:
            phaseInc1 = clampedFreq * tableSamplesPerHz
            decayMul1 = df.bassBody
            decayMul2 = df.bassPluck
            decayMul3 = df.bassMain
        case .pad:
            phaseInc1 = (clampedFreq * 0.9968) * tableSamplesPerHz
            phaseInc2 = (clampedFreq * 1.0032) * tableSamplesPerHz
            decayMul1 = df.padSustain
        case .drums:
            switch event.drumVoice {
            case .kick:
                // phase2 drives the 1450 Hz bipolar transient click burst (zero DC offset)
                phaseInc2 = 1450.0 * tableSamplesPerHz
                decayMul1 = df.kickSweep
                decayMul2 = df.kickBody
                decayMul3 = df.kickClick
            case .snare:
                phaseInc1 = 190.0 * tableSamplesPerHz
                decayMul1 = df.snareShell
                decayMul2 = df.snareWire
            case .hat:
                phaseInc1 = 6480.0 * tableSamplesPerHz
                phaseInc2 = 9120.0 * tableSamplesPerHz
                decayMul1 = df.hatMain
            case .rim:
                phaseInc1 = 680.0 * tableSamplesPerHz
                decayMul1 = df.rimSecond
                decayMul2 = df.rimMain
            case .clap:
                decayMul1 = df.clapBurst1
                decayMul2 = df.clapBurst2
                decayMul3 = df.clapBurst3
                decayMul4 = df.clapTail
            }
        }

        let durationSamples = max(1, Int((baseDuration * sampleRate).rounded()))

        voices[slotIndex] = VoiceSlot(
            active: true,
            instrument: event.instrument,
            drumVoice: event.drumVoice,
            velocity: safeVel,
            gainL: Float(cos(angle)),
            gainR: Float(sin(angle)),
            phase1: 0.0,
            phase2: 0.0,
            phaseInc1: phaseInc1,
            phaseInc2: phaseInc2,
            elapsedSamples: 0,
            durationSamples: durationSamples,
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

    /// Bulletproof CoreAudio render entrypoint.
    /// Returns `true` when the rendered buffer is pure silence (for `AVAudioSourceNode`'s `isSilence` flag).
    @discardableResult
    func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> Bool {
        guard frameCount > 0 else { return true }
        let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard !abl.isEmpty else { return true }

        // Always zero any extra output channels beyond stereo (e.g., 4+ channel hardware routes)
        if abl.count > 2 {
            for ch in 2..<abl.count {
                if let extraData = abl[ch].mData, abl[ch].mDataByteSize > 0 {
                    memset(extraData, 0, Int(abl[ch].mDataByteSize))
                }
            }
        }

        guard let data0 = abl[0].mData else { return true }
        let floatSize = MemoryLayout<Float>.size

        if abl.count >= 2 {
            // Standard non-interleaved stereo
            guard let data1 = abl[1].mData else {
                let cap0 = Int(abl[0].mDataByteSize) / floatSize
                let safeFrames = min(frameCount, cap0)
                if safeFrames > 0 {
                    memset(data0, 0, safeFrames * floatSize)
                }
                return true
            }
            let cap0 = Int(abl[0].mDataByteSize) / floatSize
            let cap1 = Int(abl[1].mDataByteSize) / floatSize
            let safeFrames = min(frameCount, cap0, cap1)
            guard safeFrames > 0 else { return true }

            let outL = data0.assumingMemoryBound(to: Float.self)
            let outR = data1.assumingMemoryBound(to: Float.self)
            let hadAudio = renderCore(frameCount: safeFrames, outL: outL, outR: outR)
            return !hadAudio
        }

        // Single-buffer ABL: mono (mNumberChannels == 1) or interleaved stereo/multi-channel
        let channels = max(1, Int(abl[0].mNumberChannels))
        let capFrames = Int(abl[0].mDataByteSize) / (floatSize * channels)
        let safeFrames = min(frameCount, capFrames)
        guard safeFrames > 0 else { return true }

        let dst = data0.assumingMemoryBound(to: Float.self)
        var offset = 0
        var anyAudio = false

        while offset < safeFrames {
            let chunk = min(safeFrames - offset, Self.scratchCapacity)
            let chunkAudio = renderCore(frameCount: chunk, outL: scratchL, outR: scratchR)
            if chunkAudio { anyAudio = true }

            if channels == 2 {
                // Interleaved stereo
                for i in 0..<chunk {
                    let base = (offset + i) * 2
                    dst[base] = scratchL[i]
                    dst[base + 1] = scratchR[i]
                }
            } else if channels == 1 {
                // Mono downmix
                for i in 0..<chunk {
                    dst[offset + i] = (scratchL[i] + scratchR[i]) * 0.5
                }
            } else {
                // Multi-channel interleaved: populate L/R and zero extra channels
                for i in 0..<chunk {
                    let base = (offset + i) * channels
                    dst[base] = scratchL[i]
                    dst[base + 1] = scratchR[i]
                    for c in 2..<channels {
                        dst[base + c] = 0.0
                    }
                }
            }
            offset += chunk
        }
        return !anyAudio
    }

    /// Pure-Swift offline stereo Float32 render path sharing the exact synthesis core as real-time CoreAudio.
    func renderOffline(frameCount: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        guard frameCount > 0 else { return }
        _ = renderCore(frameCount: frameCount, outL: left, outR: right)
    }

    /// Voice-outer / frame-inner synthesis core. Returns `true` if any active audio was rendered.
    private func renderCore(
        frameCount: Int,
        outL: UnsafeMutablePointer<Float>,
        outR: UnsafeMutablePointer<Float>
    ) -> Bool {
        drainPendingEventsIntoVoices()

        let byteCount = frameCount * MemoryLayout<Float>.size
        memset(outL, 0, byteCount)
        memset(outR, 0, byteCount)

        let lut = SineLUT.table
        let wrapPeriod = SineLUT.wrapPeriod
        let dt = dtFloat
        let fastFadeStep = dt / 0.012 // 12ms click-free bass damping
        let masterFadeStep = dt / 0.010 // 10ms click-free master stop ramp
        let tablePerHz = tableSamplesPerHz

        var anyActiveVoice = false

        for idx in 0..<Self.voicePoolSize {
            guard voices[idx].active else { continue }

            // Copy VoiceSlot onto stack once per voice (zero pointer indirection / exclusivity checks in inner loop)
            var v = voices[idx]

            if v.delayRemaining >= frameCount {
                v.delayRemaining -= frameCount
                voices[idx] = v
                anyActiveVoice = true
                continue
            }

            let startFrame = v.delayRemaining
            v.delayRemaining = 0

            let remainingSamples = v.durationSamples - v.elapsedSamples
            if remainingSamples <= 0 {
                v.active = false
                voices[idx] = v
                continue
            }

            let endFrame = min(frameCount, startFrame + remainingSamples)
            anyActiveVoice = true

            let durFloat = Float(v.durationSamples) * dt
            let gL = v.gainL
            let gR = v.gainR
            let vel = v.velocity
            let isFading = v.fastFadeOut
            var fadeGain = v.fastFadeGain
            var elapsed = v.elapsedSamples

            switch v.instrument {
            case .lead:
                var p1 = v.phase1
                var p2 = v.phase2
                let inc1 = v.phaseInc1
                let inc2 = v.phaseInc2
                var e1 = v.env1
                var e2 = v.env2
                let d1 = v.decayMul1
                let d2 = v.decayMul2
                let invAtk: Float = 1.0 / 0.006
                let invTail: Float = 1.0 / 0.035

                for frame in startFrame..<endFrame {
                    p1 += inc1
                    if p1 >= wrapPeriod { p1 -= wrapPeriod }
                    p2 += inc2
                    if p2 >= wrapPeriod { p2 -= wrapPeriod }

                    let harmEnv = e1
                    let decay = e2
                    e1 *= d1
                    e2 *= d2

                    let t = Float(elapsed) * dt
                    let w1 = SineLUT.sample(p1, table: lut)
                        + 0.34 * SineLUT.sample(2.0 * p1, table: lut) * harmEnv
                        + 0.16 * SineLUT.sample(3.0 * p1, table: lut) * harmEnv
                        + 0.06 * SineLUT.sample(4.0 * p1, table: lut) * harmEnv
                    let w2 = SineLUT.sample(p2, table: lut)
                        + 0.22 * SineLUT.sample(2.0 * p2, table: lut) * harmEnv
                    let attack = min(1.0, t * invAtk)
                    let tail = min(1.0, (durFloat - t) * invTail)
                    var mono = (w1 * 0.65 + w2 * 0.35) * attack * decay * tail * vel * 0.27

                    if isFading {
                        fadeGain -= fastFadeStep
                        if fadeGain <= 0.0 {
                            v.active = false
                            break
                        }
                        mono *= fadeGain
                    }

                    outL[frame] += mono * gL
                    outR[frame] += mono * gR
                    elapsed += 1
                }
                v.phase1 = p1
                v.phase2 = p2
                v.env1 = e1
                v.env2 = e2

            case .piano:
                var p = v.phase1
                var tremP = v.phase2
                let inc1 = v.phaseInc1
                let inc2 = v.phaseInc2
                var e1 = v.env1
                var e2 = v.env2
                var e3 = v.env3
                let d1 = v.decayMul1
                let d2 = v.decayMul2
                let d3 = v.decayMul3
                let invAtk: Float = 1.0 / 0.004
                let invTail: Float = 1.0 / 0.065

                for frame in startFrame..<endFrame {
                    p += inc1
                    if p >= wrapPeriod { p -= wrapPeriod }
                    let curTrem = tremP
                    tremP += inc2
                    if tremP >= wrapPeriod { tremP -= wrapPeriod }

                    let secondEnv = e1
                    let tineEnv = e2
                    let decay = e3
                    e1 *= d1
                    e2 *= d2
                    e3 *= d3

                    let t = Float(elapsed) * dt
                    let fundamental = SineLUT.sample(p, table: lut) * 0.80
                    let second = SineLUT.sample(2.0 * p, table: lut) * secondEnv * 0.22
                    let tine = (SineLUT.sample(4.0 * p, table: lut) * 0.14
                        + SineLUT.sample(7.0 * p, table: lut) * 0.06) * tineEnv
                    let tremolo = 1.0 + 0.045 * SineLUT.sample(curTrem, table: lut)
                    let attack = min(1.0, t * invAtk)
                    let tail = min(1.0, (durFloat - t) * invTail)
                    var mono = (fundamental + second + tine) * tremolo * attack * decay * tail * vel * 0.23

                    if isFading {
                        fadeGain -= fastFadeStep
                        if fadeGain <= 0.0 {
                            v.active = false
                            break
                        }
                        mono *= fadeGain
                    }

                    outL[frame] += mono * gL
                    outR[frame] += mono * gR
                    elapsed += 1
                }
                v.phase1 = p
                v.phase2 = tremP
                v.env1 = e1
                v.env2 = e2
                v.env3 = e3

            case .bass:
                var p = v.phase1
                let inc1 = v.phaseInc1
                var e1 = v.env1
                var e2 = v.env2
                var e3 = v.env3
                let d1 = v.decayMul1
                let d2 = v.decayMul2
                let d3 = v.decayMul3
                let invAtk: Float = 1.0 / 0.005
                let invTail: Float = 1.0 / 0.030

                for frame in startFrame..<endFrame {
                    p += inc1
                    if p >= wrapPeriod { p -= wrapPeriod }

                    let bodyEnv = e1
                    let pluckEnv = e2
                    let decay = e3
                    e1 *= d1
                    e2 *= d2
                    e3 *= d3

                    let t = Float(elapsed) * dt
                    let sub = SineLUT.sample(p, table: lut) * 0.72
                    let body = SineLUT.sample(2.0 * p, table: lut) * bodyEnv * 0.28
                    let pluck = SineLUT.sample(3.0 * p, table: lut) * pluckEnv * 0.11
                    let attack = min(1.0, t * invAtk)
                    let tail = min(1.0, (durFloat - t) * invTail)
                    var mono = (sub + body + pluck) * attack * decay * tail * vel * 0.40

                    if isFading {
                        fadeGain -= fastFadeStep
                        if fadeGain <= 0.0 {
                            v.active = false
                            break
                        }
                        mono *= fadeGain
                    }

                    outL[frame] += mono * gL
                    outR[frame] += mono * gR
                    elapsed += 1
                }
                v.phase1 = p
                v.env1 = e1
                v.env2 = e2
                v.env3 = e3

            case .pad:
                var p1 = v.phase1
                var p2 = v.phase2
                let inc1 = v.phaseInc1
                let inc2 = v.phaseInc2
                var e1 = v.env1
                let d1 = v.decayMul1
                let invAtk: Float = 1.0 / 0.22
                let invTail: Float = 1.0 / 0.22

                for frame in startFrame..<endFrame {
                    p1 += inc1
                    if p1 >= wrapPeriod { p1 -= wrapPeriod }
                    p2 += inc2
                    if p2 >= wrapPeriod { p2 -= wrapPeriod }

                    let t = Float(elapsed) * dt
                    let rawAtk = min(1.0, t * invAtk)
                    let attack = rawAtk * rawAtk
                    let sustainDecay = e1
                    if t >= 0.24 {
                        e1 *= d1
                    }
                    let tail = min(1.0, (durFloat - t) * invTail)
                    var env = attack * sustainDecay * tail * vel * 0.165

                    if isFading {
                        fadeGain -= fastFadeStep
                        if fadeGain <= 0.0 {
                            v.active = false
                            break
                        }
                        env *= fadeGain
                    }

                    let shimmer1 = SineLUT.sample(p1, table: lut)
                        + 0.12 * SineLUT.sample(1.5 * p1, table: lut)
                        + 0.14 * SineLUT.sample(2.0 * p1, table: lut)
                    let shimmer2 = SineLUT.sample(p2, table: lut)
                        + 0.12 * SineLUT.sample(1.5 * p2, table: lut)
                        + 0.14 * SineLUT.sample(2.0 * p2, table: lut)
                    outL[frame] += (shimmer1 * 0.74 + shimmer2 * 0.26) * env
                    outR[frame] += (shimmer1 * 0.26 + shimmer2 * 0.74) * env
                    elapsed += 1
                }
                v.phase1 = p1
                v.phase2 = p2
                v.env1 = e1

            case .drums:
                let invAtk: Float = 1.0 / 0.0018
                let invTail: Float = 1.0 / 0.015
                var rng = rngState
                var prevN = v.prevNoise

                switch v.drumVoice {
                case .kick:
                    var p1 = v.phase1
                    var p2 = v.phase2
                    let inc2 = v.phaseInc2
                    var e1 = v.env1
                    var e2 = v.env2
                    var e3 = v.env3
                    let d1 = v.decayMul1
                    let d2 = v.decayMul2
                    let d3 = v.decayMul3

                    for frame in startFrame..<endFrame {
                        let n = Self.nextNoise(&rng)
                        let hpNoise = n - prevN * 0.72
                        prevN = n

                        let sweepEnv = e1
                        let bodyEnv = e2
                        let clickEnv = e3
                        e1 *= d1
                        e2 *= d2
                        e3 *= d3

                        let sweepFreq: Float = 48.0 + 112.0 * sweepEnv
                        p1 += sweepFreq * tablePerHz
                        if p1 >= wrapPeriod { p1 -= wrapPeriod }
                        p2 += inc2
                        if p2 >= wrapPeriod { p2 -= wrapPeriod }

                        let t = Float(elapsed) * dt
                        let attack = min(1.0, t * invAtk)
                        let tail = min(1.0, (durFloat - t) * invTail)
                        let body = SineLUT.sample(p1, table: lut) * bodyEnv
                        // Bipolar transient beater click (zero DC offset)
                        let click = (SineLUT.sample(p2, table: lut) * 0.14 + hpNoise * 0.045) * clickEnv
                        let mono = (body + click) * attack * tail * vel * 0.62

                        outL[frame] += mono * gL
                        outR[frame] += mono * gR
                        elapsed += 1
                    }
                    v.phase1 = p1
                    v.phase2 = p2
                    v.env1 = e1
                    v.env2 = e2
                    v.env3 = e3

                case .snare:
                    var p1 = v.phase1
                    let inc1 = v.phaseInc1
                    var e1 = v.env1
                    var e2 = v.env2
                    let d1 = v.decayMul1
                    let d2 = v.decayMul2

                    for frame in startFrame..<endFrame {
                        let n = Self.nextNoise(&rng)
                        let wire = n - prevN * 0.32
                        prevN = n

                        let curP = p1
                        p1 += inc1
                        if p1 >= wrapPeriod { p1 -= wrapPeriod }

                        let shellEnv = e1
                        let wireEnv = e2
                        e1 *= d1
                        e2 *= d2

                        let t = Float(elapsed) * dt
                        let attack = min(1.0, t * invAtk)
                        let tail = min(1.0, (durFloat - t) * invTail)
                        let shell = SineLUT.sample(curP, table: lut) * shellEnv * 0.34
                        let wireNoise = wire * wireEnv * 0.44
                        let mono = (shell + wireNoise) * attack * tail * vel * 0.50

                        outL[frame] += mono * gL
                        outR[frame] += mono * gR
                        elapsed += 1
                    }
                    v.phase1 = p1
                    v.env1 = e1
                    v.env2 = e2

                case .hat:
                    var p1 = v.phase1
                    var p2 = v.phase2
                    let inc1 = v.phaseInc1
                    let inc2 = v.phaseInc2
                    var e1 = v.env1
                    let d1 = v.decayMul1

                    for frame in startFrame..<endFrame {
                        let n = Self.nextNoise(&rng)
                        let hpNoise = (n - prevN * 0.84) * 0.28
                        prevN = n

                        let curP1 = p1
                        let curP2 = p2
                        p1 += inc1
                        if p1 >= wrapPeriod { p1 -= wrapPeriod }
                        p2 += inc2
                        if p2 >= wrapPeriod { p2 -= wrapPeriod }

                        let hatEnv = e1
                        e1 *= d1

                        let t = Float(elapsed) * dt
                        let attack = min(1.0, t * invAtk)
                        let tail = min(1.0, (durFloat - t) * invTail)
                        let metallic = SineLUT.sample(curP1, table: lut) * 0.10
                            + SineLUT.sample(curP2, table: lut) * 0.06
                        let mono = (hpNoise + metallic) * hatEnv * attack * tail * vel * 0.38

                        outL[frame] += mono * gL
                        outR[frame] += mono * gR
                        elapsed += 1
                    }
                    v.phase1 = p1
                    v.phase2 = p2
                    v.env1 = e1

                case .rim:
                    var p1 = v.phase1
                    let inc1 = v.phaseInc1
                    var e1 = v.env1
                    var e2 = v.env2
                    let d1 = v.decayMul1
                    let d2 = v.decayMul2

                    for frame in startFrame..<endFrame {
                        let curP = p1
                        p1 += inc1
                        if p1 >= wrapPeriod { p1 -= wrapPeriod }

                        let f2Env = e1
                        let mainEnv = e2
                        e1 *= d1
                        e2 *= d2

                        let t = Float(elapsed) * dt
                        let attack = min(1.0, t * invAtk)
                        let tail = min(1.0, (durFloat - t) * invTail)
                        let f1 = SineLUT.sample(curP, table: lut)
                        let f2 = SineLUT.sample(2.0 * curP, table: lut) * f2Env * 0.30
                        let mono = (f1 + f2) * mainEnv * attack * tail * vel * 0.40

                        outL[frame] += mono * gL
                        outR[frame] += mono * gR
                        elapsed += 1
                    }
                    v.phase1 = p1
                    v.env1 = e1
                    v.env2 = e2

                case .clap:
                    var e1 = v.env1
                    var e2 = v.env2
                    var e3 = v.env3
                    var e4 = v.env4
                    let d1 = v.decayMul1
                    let d2 = v.decayMul2
                    let d3 = v.decayMul3
                    let d4 = v.decayMul4
                    let invBurstAtk: Float = 1.0 / 0.0012

                    for frame in startFrame..<endFrame {
                        let n = Self.nextNoise(&rng)
                        let bpNoise = n - prevN * 0.45
                        prevN = n

                        let t = Float(elapsed) * dt
                        let attack = min(1.0, t * invAtk)
                        let tail = min(1.0, (durFloat - t) * invTail)

                        let burst1: Float
                        if t < 0.009 {
                            burst1 = e1
                            e1 *= d1
                        } else {
                            burst1 = 0.0
                        }

                        let burst2: Float
                        if t >= 0.011 && t < 0.020 {
                            let cur = e2
                            e2 *= d2
                            let b2Atk = min(1.0, (t - 0.011) * invBurstAtk)
                            burst2 = cur * 0.90 * b2Atk
                        } else {
                            burst2 = 0.0
                        }

                        let burst3: Float
                        if t >= 0.022 && t < 0.032 {
                            let cur = e3
                            e3 *= d3
                            let b3Atk = min(1.0, (t - 0.022) * invBurstAtk)
                            burst3 = cur * 0.95 * b3Atk
                        } else {
                            burst3 = 0.0
                        }

                        let reverbTail: Float
                        if t >= 0.022 {
                            let cur = e4
                            e4 *= d4
                            let tAtk = min(1.0, (t - 0.022) * invBurstAtk)
                            reverbTail = cur * 0.62 * tAtk
                        } else {
                            reverbTail = 0.0
                        }

                        let env = max(max(burst1, burst2), max(burst3, reverbTail))
                        let mono = bpNoise * env * attack * tail * vel * 0.48

                        outL[frame] += mono * gL
                        outR[frame] += mono * gR
                        elapsed += 1
                    }
                    v.env1 = e1
                    v.env2 = e2
                    v.env3 = e3
                    v.env4 = e4
                }

                v.prevNoise = prevN
                rngState = rng
            }

            v.fastFadeGain = fadeGain
            v.elapsedSamples = elapsed
            if elapsed >= v.durationSamples {
                v.active = false
            }
            voices[idx] = v
        }

        guard anyActiveVoice else {
            if masterFadeOutActive {
                masterFadeOutActive = false
                masterFadeGain = 1.0
            }
            return false
        }

        // Master bus soft-clipping limiter + 10ms fade-out ramp + NaN/Inf/[-0.98, 0.98] firewall
        var fadeActive = masterFadeOutActive
        var fadeGain = masterFadeGain
        var finishedFade = false

        for frame in 0..<frameCount {
            var l = tanhf(outL[frame] * 0.90) * 0.82
            var r = tanhf(outR[frame] * 0.90) * 0.82

            if fadeActive {
                l *= fadeGain
                r *= fadeGain
                fadeGain -= masterFadeStep
                if fadeGain <= 0.0 {
                    fadeGain = 0.0
                    finishedFade = true
                }
            }

            if !l.isFinite {
                l = 0.0
            } else if l > 0.98 {
                l = 0.98
            } else if l < -0.98 {
                l = -0.98
            }

            if !r.isFinite {
                r = 0.0
            } else if r > 0.98 {
                r = 0.98
            } else if r < -0.98 {
                r = -0.98
            }

            outL[frame] = l
            outR[frame] = r
        }

        if finishedFade {
            for idx in 0..<Self.voicePoolSize {
                voices[idx].active = false
            }
            fadeActive = false
            fadeGain = 1.0
        }
        masterFadeOutActive = fadeActive
        masterFadeGain = fadeGain

        return true
    }

    @inline(__always)
    private func drainPendingEventsIntoVoices() {
        if OSAtomicCompareAndSwap32Barrier(1, 0, fadeOutFlagPtr) {
            masterFadeOutActive = true
        }
        if OSAtomicCompareAndSwap32Barrier(1, 0, clearFlagPtr) {
            for idx in 0..<Self.voicePoolSize {
                voices[idx].active = false
            }
            masterFadeOutActive = false
            masterFadeGain = 1.0
            let currentW = OSAtomicAdd32Barrier(0, writeIndexPtr)
            let oldR = readIndexPtr.pointee
            _ = OSAtomicCompareAndSwap32Barrier(oldR, currentW, readIndexPtr)
            return
        }

        let r0 = readIndexPtr.pointee
        let w = OSAtomicAdd32Barrier(0, writeIndexPtr)
        var r = r0
        var drained: Int32 = 0
        let maxPerCallback = Int32(Self.ringCapacity)
        while r != w && drained < maxPerCallback {
            let event = ringBuffer[Int(r) & Self.ringMask]
            spawnVoice(from: event)
            r &+= 1
            drained &+= 1
        }
        if drained > 0 {
            OSMemoryBarrier()
            _ = OSAtomicCompareAndSwap32Barrier(r0, r, readIndexPtr)
        }
    }
}

/// Safe, zero-external-file polyphonic 5-instrument synthesizer (`AVAudioEngine` + `AVAudioSourceNode`).
/// Strictly STOPPED by default (0% idle CPU), shares a single serial audio queue with `StudioRhythmAudioEngine`,
/// configures `.playback` + 512-frame IO buffer at hardware sample rate, automatically recovers from
/// `AVAudioEngineConfigurationChange` / interruptions / route changes / media resets, and fades out
/// smoothly over 10ms before stop.
@MainActor
internal final class StudioSongSynthEngine {
    /// Shared serial CoreAudio lifecycle queue preventing `StudioSongSynthEngine` & `StudioRhythmAudioEngine`
    /// from racing `AVAudioSession` activation/teardown when switching labs.
    internal nonisolated static let sharedAudioQueue = DispatchQueue(
        label: "com.haskelllearning.audio.shared",
        qos: .userInitiated
    )

    /// Shared `.playback` + `[.mixWithOthers]` + 512-frame (~10.67ms @ 48kHz) session helper.
    internal nonisolated static func configureSharedAudioSession() -> Double {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        } catch {
            // Gracefully degrade on Simulator or restricted routes
        }
        do {
            try session.setPreferredIOBufferDuration(0.010667)
        } catch {
            // Hardware may clamp to nearest supported IO buffer duration
        }
        do {
            try session.setActive(true, options: [])
        } catch {
            // Gracefully degrade on Simulator without audio device
        }
        return session.sampleRate
    }

    /// Resolves actual hardware output sample rate (`outputNode` -> `AVAudioSession` -> `48_000`)
    /// so `AVAudioEngine` never incurs an implicit `AUConverter` or cold-start HAL mismatch.
    internal nonisolated static func resolveHardwareSampleRate(
        outputNode: AVAudioOutputNode,
        sessionSampleRate: Double
    ) -> Double {
        let outRate = outputNode.outputFormat(forBus: 0).sampleRate
        if outRate.isFinite && outRate > 8_000 {
            return outRate
        }
        if sessionSampleRate.isFinite && sessionSampleRate > 8_000 {
            return sessionSampleRate
        }
        return 48_000
    }

    /// Accessed exclusively on `sharedAudioQueue`.
    private final class SynthCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var sourceNode: AVAudioSourceNode?
        var dspState: StudioSongDSPState?
        var isRunning: Bool = false
        var currentSampleRate: Double = 48_000
    }

    private final class ObserverTokenBox: @unchecked Sendable {
        var tokens: [NSObjectProtocol] = []
        deinit {
            for token in tokens {
                NotificationCenter.default.removeObserver(token)
            }
        }
    }

    private struct RuntimeSnapshot {
        var dsp: StudioSongDSPState?
        var engine: AVAudioEngine?
        var isStarting: Bool = false
        var isInterrupted: Bool = false
    }

    private let core = SynthCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private let runtimeLock = OSAllocatedUnfairLock(initialState: RuntimeSnapshot())
    private let sampleRateLock = OSAllocatedUnfairLock<Double>(initialState: 48_000)
    private let observerBox = ObserverTokenBox()
    private var isDesiredActive: Bool = false
    private var auditionAutoStopTask: Task<Void, Never>?

    init() {
        installLifecycleObservers()
    }

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = runtimeLock.withLock { state -> StudioSongDSPState? in
            let prev = state.dsp
            state.dsp = nil
            state.engine = nil
            state.isStarting = false
            return prev
        }
        oldDSP?.requestClearAll()
        let coreRef = core
        Self.sharedAudioQueue.async {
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

    private func installLifecycleObservers() {
        let nc = NotificationCenter.default

        let interruptionToken = nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleAudioSessionInterruption(rawType: rawType, rawOptions: rawOptions)
            }
        }

        let routeToken = nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            let rawReason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleAudioRouteChange(rawReason: rawReason)
            }
        }

        let mediaResetToken = nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleMediaServicesReset()
            }
        }

        let configToken = nc.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            guard let self else { return }
            let changedEngine = notification.object as AnyObject?
            let matchesOwnEngine = self.runtimeLock.withLock { state in
                guard let current = state.engine else { return false }
                return changedEngine === current
            }
            guard matchesOwnEngine else { return }
            Task { @MainActor [weak self] in
                self?.handleEngineConfigurationChange()
            }
        }

        observerBox.tokens = [interruptionToken, routeToken, mediaResetToken, configToken]
    }

    private func handleAudioSessionInterruption(rawType: UInt?, rawOptions: UInt?) {
        guard let rawType, let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        switch type {
        case .began:
            let prevDSP = runtimeLock.withLock { state -> StudioSongDSPState? in
                state.isInterrupted = true
                return state.dsp
            }
            prevDSP?.requestClearAll()
            let coreRef = core
            Self.sharedAudioQueue.async {
                coreRef.dspState?.requestClearAll()
                coreRef.engine?.pause()
                coreRef.isRunning = false
            }

        case .ended:
            runtimeLock.withLock { $0.isInterrupted = false }
            let options = rawOptions.map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            if isDesiredActive && (options.contains(.shouldResume) || options.isEmpty) {
                rebuildAndStartEngine(forceRebuild: true)
            }

        @unknown default:
            break
        }
    }

    private func handleAudioRouteChange(rawReason: UInt?) {
        guard isDesiredActive else { return }
        let isInterrupted = runtimeLock.withLock { $0.isInterrupted }
        guard !isInterrupted else { return }

        let reason = rawReason.flatMap { AVAudioSession.RouteChangeReason(rawValue: $0) }
        let sessionRate = AVAudioSession.sharedInstance().sampleRate
        let currentRate = sampleRateLock.withLock { $0 }
        let engineStopped = runtimeLock.withLock { state in
            !state.isStarting && !(state.engine?.isRunning ?? false)
        }
        let rateChanged = sessionRate.isFinite && sessionRate > 8_000 && abs(sessionRate - currentRate) > 1.0

        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable, .routeConfigurationChange, .wakeFromSleep:
            rebuildAndStartEngine(forceRebuild: true)
        default:
            // Ignore self-triggered `.categoryChange` unless engine stopped or hardware sample rate changed
            if engineStopped || rateChanged {
                rebuildAndStartEngine(forceRebuild: true)
            }
        }
    }

    private func handleMediaServicesReset() {
        runtimeLock.withLock {
            $0.isInterrupted = false
            $0.dsp = nil
            $0.engine = nil
            $0.isStarting = false
        }
        guard isDesiredActive else { return }
        rebuildAndStartEngine(forceRebuild: true)
    }

    private func handleEngineConfigurationChange() {
        guard isDesiredActive else { return }
        let isInterrupted = runtimeLock.withLock { $0.isInterrupted }
        guard !isInterrupted else { return }
        rebuildAndStartEngine(forceRebuild: true)
    }

    func prepareAndStartIfPossible() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        if isDesiredActive {
            let needsRecovery = runtimeLock.withLock { state in
                !state.isInterrupted && !state.isStarting && !(state.engine?.isRunning ?? false)
            }
            if needsRecovery {
                rebuildAndStartEngine(forceRebuild: true)
            }
            return
        }
        isDesiredActive = true
        rebuildAndStartEngine(forceRebuild: false)
    }

    private func rebuildAndStartEngine(forceRebuild: Bool) {
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }
        runtimeLock.withLock { state in
            state.isStarting = true
            if forceRebuild {
                state.dsp?.requestClearAll()
                state.dsp = nil
                state.engine = nil
            }
        }

        let coreRef = core
        let genLock = generationLock
        let rtLock = runtimeLock
        let rateLock = sampleRateLock

        Self.sharedAudioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }

            if forceRebuild || (coreRef.engine != nil && coreRef.engine?.isRunning == false) {
                coreRef.dspState?.requestClearAll()
                coreRef.engine?.stop()
                coreRef.engine?.reset()
                coreRef.engine = nil
                coreRef.sourceNode = nil
                coreRef.dspState = nil
                coreRef.isRunning = false
            } else if coreRef.isRunning, coreRef.engine?.isRunning == true {
                rtLock.withLock { state in
                    state.dsp = coreRef.dspState
                    state.engine = coreRef.engine
                    state.isStarting = false
                }
                return
            }

            let sessionRate = Self.configureSharedAudioSession()
            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            let resolvedRate = Self.resolveHardwareSampleRate(
                outputNode: newEngine.outputNode,
                sessionSampleRate: sessionRate
            )
            guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2) else {
                rtLock.withLock { $0.isStarting = false }
                return
            }

            let newDSP = StudioSongDSPState(sampleRate: resolvedRate)
            let newSource = AVAudioSourceNode(format: stereoFormat) { isSilence, _, frameCount, audioBufferList -> OSStatus in
                let silent = newDSP.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
                isSilence.pointee = ObjCBool(silent)
                return noErr
            }

            newEngine.attach(newSource)
            newEngine.connect(newSource, to: newEngine.mainMixerNode, format: stereoFormat)
            newEngine.connect(newEngine.mainMixerNode, to: newEngine.outputNode, format: nil)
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
                coreRef.currentSampleRate = resolvedRate
                rateLock.withLock { $0 = resolvedRate }
                rtLock.withLock { state in
                    state.dsp = newDSP
                    state.engine = newEngine
                    state.isStarting = false
                }
            } catch {
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.sourceNode = nil
                coreRef.dspState = nil
                coreRef.isRunning = false
                rtLock.withLock { state in
                    state.dsp = nil
                    state.engine = nil
                    state.isStarting = false
                }
            }
        }
    }

    func trigger(_ events: [StudioSynthTriggerEvent]) {
        guard isDesiredActive, !events.isEmpty else { return }

        // Health-check: if CoreAudio silently stopped `AVAudioEngine` without a notification,
        // automatically recover instead of dropping beats into permanent silence!
        let snapshot = runtimeLock.withLock { $0 }
        if !snapshot.isInterrupted {
            if let dsp = snapshot.dsp, let engine = snapshot.engine, engine.isRunning {
                dsp.enqueue(events)
                return
            }
            if !snapshot.isStarting {
                rebuildAndStartEngine(forceRebuild: true)
            }
        }

        // Cold-start / recovery path: serialize immediately behind in-flight sharedAudioQueue start
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock
        Self.sharedAudioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen,
                  coreRef.isRunning,
                  coreRef.engine?.isRunning == true else { return }
            coreRef.dspState?.enqueue(events)
        }
    }

    /// Plays a gentle instant preview note when the user paints on the sequencer while paused,
    /// then automatically tears down `AVAudioEngine` after 2.4s of silence (exceeding Pad's 2.25s tail)
    /// to preserve 0% idle CPU with zero abrupt tail cut.
    func audition(_ event: StudioSynthTriggerEvent, keepAliveForPlayback: Bool) {
        if !isDesiredActive {
            prepareAndStartIfPossible()
        }
        trigger([event])

        if !keepAliveForPlayback {
            auditionAutoStopTask?.cancel()
            auditionAutoStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                guard !Task.isCancelled else { return }
                self?.stopAndRelease()
            }
        }
    }

    func stopAndRelease() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        isDesiredActive = false
        let stopGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }
        let oldDSP = runtimeLock.withLock { state -> StudioSongDSPState? in
            let prev = state.dsp
            state.dsp = nil
            state.engine = nil
            state.isStarting = false
            return prev
        }
        // Trigger smooth 10ms master fade-out ramp before stopping CoreAudio (zero stop click)
        oldDSP?.requestFadeOutAndClear()

        let coreRef = core
        let genLock = generationLock
        Self.sharedAudioQueue.async {
            if coreRef.isRunning, coreRef.engine?.isRunning == true {
                coreRef.dspState?.requestFadeOutAndClear()
                // Allow the RT callback ~15ms to complete the 10ms master fade-out ramp,
                // aborting immediately if a new Play generation starts during the fade window.
                for _ in 0..<3 {
                    guard genLock.withLock({ $0 }) == stopGen else { break }
                    usleep(5_000)
                }
            }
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

                let now = clock.now
                if nextTick < now - .milliseconds(80) {
                    // Re-anchor after MainActor stalls so missed beats never burst-fire into CoreAudio
                    nextTick = now
                }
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

