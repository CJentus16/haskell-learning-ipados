import Observation
import SwiftUI
import UIKit

// MARK: - Instrument 04 Main Workspace View

private enum StrudelStudioLoopMode: String, CaseIterable, Identifiable, Hashable {
    case fullSong
    case singleBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullSong: return "整曲循环"
        case .singleBar: return "单节精修"
        }
    }
}

private struct StrudelDestructiveDialogsModifier: ViewModifier {
    @Binding var showClearWholeSong: Bool
    @Binding var pendingClearSlot: StudioDraftSlot?
    let onConfirmClearWholeSong: () -> Void
    let onConfirmClearSlot: (StudioDraftSlot) -> Void

    private var slotDialogPresented: Binding<Bool> {
        Binding(
            get: { pendingClearSlot != nil },
            set: { presented in
                if !presented {
                    pendingClearSlot = nil
                }
            }
        )
    }

    private var slotDialogTitle: String {
        if let slot = pendingClearSlot {
            return "清空\(slot.title)已保存的草稿？"
        }
        return "清空槽位草稿？"
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "清空整首 4 小节曲目？",
                isPresented: $showClearWholeSong,
                titleVisibility: .visible
            ) {
                Button("清空整曲", role: .destructive) {
                    onConfirmClearWholeSong()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清空当前全部 4 小节的音符与鼓点编排，此操作无法撤销。")
            }
            .confirmationDialog(
                slotDialogTitle,
                isPresented: slotDialogPresented,
                titleVisibility: .visible,
                presenting: pendingClearSlot
            ) { slot in
                Button("清空\(slot.title)", role: .destructive) {
                    onConfirmClearSlot(slot)
                    pendingClearSlot = nil
                }
                Button("取消", role: .cancel) {
                    pendingClearSlot = nil
                }
            } message: { slot in
                Text("将永久删除\(slot.title)中保存的编曲草稿。")
            }
    }
}

public struct StrudelSongStudioView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    @State private var activeStarter: StudioSongStarter = .preludeDMinor
    @State private var isUserEdited: Bool = false
    @State private var editingBarIndex: Int = 2 // Open directly on Bar 3 so users immediately see the rich Lead + Chord + Bass groove!
    @State private var selectedInstrument: StudioInstrument = .lead
    @State private var selectedScale: StudioMusicalScale = .dMinorPentatonic
    @State private var bpm: Int = 104
    @State private var loopSingleBar: Bool = false
    @State private var mutedInstruments: Set<StudioInstrument> = []
    @State private var soloedInstruments: Set<StudioInstrument> = []
    @State private var activeTransforms: [StudioSongTransform] = []

    /// Strictly isolated 120fps clock: NEVER read in parent `body`!
    @State private var playbackClock = SongPlaybackClock()

    // Draft persistence, 3 persistent slots, WAV offline render & debounced syntax highlighting state
    @State private var activeSlot: StudioDraftSlot = .slot1
    @State private var isRenderingWAV: Bool = false
    @State private var exportedWAVItem: StudioExportedWAVItem? = nil
    @State private var wavExportTask: Task<Void, Never>? = nil
    @State private var didRestoreDraft: Bool = false
    @State private var lastPersistedDraftJSON: String? = nil
    @State private var draftSaveTask: Task<Void, Never>? = nil
    @State private var highlightedStrudelCode: AttributedString = AttributedString("")
    @State private var highlightDebounceTask: Task<Void, Never>? = nil
    @State private var showClearWholeSongConfirmation: Bool = false
    @State private var pendingClearSlot: StudioDraftSlot? = nil

    private static let bpmPresets: [Int] = [88, 104, 118, 132]

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    private var currentBar: StudioSongBar {
        bars[min(max(editingBarIndex, 0), 3)]
    }

    private var transposeSemitones: Int {
        activeTransforms.contains(.transposePlus2) ? 2 : 0
    }

    private var hasArp: Bool {
        activeTransforms.contains(.arp)
    }

    private var hasEvery2Rev: Bool {
        activeTransforms.contains(.every2Rev)
    }

    public var body: some View {
        let activeBar = currentBar
        let activePattern = activeBar[selectedInstrument]
        let arpEval = StudioPureEvaluator.evaluateArp(
            pattern: activePattern,
            instrument: selectedInstrument,
            arpEnabled: hasArp
        )
        let ghostSteps = computeHarmonicGhostSteps(in: activeBar, excluding: selectedInstrument)

        VStack(alignment: .leading, spacing: 16) {
            songHeaderAndTransportPlate
            arrangementAndScaleSection
            trackMixerSection(activeBar: activeBar)
            sequencerStageSection(
                activePattern: activePattern,
                arpPrimarySteps: arpEval.primary,
                arpEchoSteps: arpEval.arpEchoes,
                ghostSteps: ghostSteps
            )
            HairlineDivider()
            combinatorsAndCodeSection
        }
        .onAppear(perform: handleStudioAppear)
        .task {
            await performInitialAsyncSetup()
        }
        .onChange(of: bars) { _, _ in handleMixOrScoreChange() }
        .onChange(of: selectedScale) { _, _ in handleMixOrScoreChange() }
        .onChange(of: bpm) { _, _ in handleMixOrScoreChange() }
        .onChange(of: loopSingleBar) { _, _ in handleTransportRoutingChange() }
        .onChange(of: editingBarIndex) { _, _ in handleTransportRoutingChange() }
        .onChange(of: selectedInstrument) { _, _ in scheduleDraftSave() }
        .onChange(of: mutedInstruments) { _, _ in handleMixOrScoreChange() }
        .onChange(of: soloedInstruments) { _, _ in handleMixOrScoreChange() }
        .onChange(of: activeTransforms) { _, _ in handleMixOrScoreChange() }
        .onChange(of: activeStarter) { _, _ in
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onDisappear(perform: handleStudioDisappear)
        .sheet(item: $exportedWAVItem) { item in
            StudioActivityShareSheet(url: item.url)
                .ignoresSafeArea()
        }
        .modifier(
            StrudelDestructiveDialogsModifier(
                showClearWholeSong: $showClearWholeSongConfirmation,
                pendingClearSlot: $pendingClearSlot,
                onConfirmClearWholeSong: clearWholeSong,
                onConfirmClearSlot: clearSlot
            )
        )
        .background(ReductionActiveModeAudioGuard {
            stopPlaybackAndFlushDraft()
        })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { stopPlaybackAndFlushDraft() }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds { stopPlaybackAndFlushDraft() }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .songStudio { stopPlaybackAndFlushDraft() }
        }
    }

    @ViewBuilder
    private var combinatorsAndCodeSection: some View {
        if isWideLandscape {
            HStack(alignment: .top, spacing: 24) {
                combinatorsSection
                    .frame(width: min(max(playgroundWidth * 0.36, 310), 388), alignment: .topLeading)

                strudelCodeWellSection
                    .padding(.leading, 24)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                    }
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                combinatorsSection
                HairlineDivider()
                strudelCodeWellSection
            }
        }
    }

    private func handleStudioAppear() {
        syncClockSnapshot()
    }

    /// Runs initial draft JSON decode + initial syntax highlight strictly off-main-thread so
    /// mounting `StrudelSongStudioView` never stalls Frame 0 on `@MainActor`.
    private func performInitialAsyncSetup() async {
        if !didRestoreDraft {
            let savedJSON = store.strudelStudioDraftJSON
            if let json = savedJSON, !json.isEmpty {
                let decoded = await Task.detached(priority: .userInitiated) {
                    Self.decodeAndSanitizeDraft(from: json)
                }.value
                guard !Task.isCancelled else { return }
                if let decoded {
                    applyDecodedDraft(decoded, rawJSON: json)
                    syncClockSnapshot()
                }
            }
            didRestoreDraft = true
        }

        guard !Task.isCancelled else { return }
        if highlightedStrudelCode.characters.isEmpty {
            let code = generatedStrudelHaskellCode
            let rendered = await Task.detached(priority: .userInitiated) {
                HaskellSyntaxHighlighter.highlight(code, onDarkWell: true)
            }.value
            guard !Task.isCancelled else { return }
            highlightedStrudelCode = rendered
        }
    }

    private func handleMixOrScoreChange() {
        syncClockSnapshot()
        scheduleCodeHighlightUpdate()
        scheduleDraftSave()
    }

    private func handleTransportRoutingChange() {
        syncClockSnapshot()
        scheduleDraftSave()
    }

    private func stopPlaybackAndFlushDraft() {
        playbackClock.stop()
        flushPendingDraftSave()
    }

    private func handleStudioDisappear() {
        playbackClock.stop()
        wavExportTask?.cancel()
        wavExportTask = nil
        isRenderingWAV = false
        highlightDebounceTask?.cancel()
        highlightDebounceTask = nil
        flushPendingDraftSave()
    }

    // MARK: Section 1 — Song Header, Starters & Hardware Transport

    private var songHeaderAndTransportPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Active Song Title + Starter Template Switchers (deterministic width branch, zero ViewThatFits)
            if isWideLandscape {
                HStack(alignment: .center, spacing: 12) {
                    songTitleGroup
                    Spacer(minLength: 8)
                    starterSwitcherStrip
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    songTitleGroup
                    starterSwitcherStrip
                }
            }

            // Bottom row: Primary Play/Stop + Live Position Badge + Loop Mode + BPM + Offline WAV Export
            if isWideLandscape {
                HStack(alignment: .center, spacing: 10) {
                    SongPlayTransportButton(
                        clock: playbackClock,
                        onStart: {
                            playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                        }
                    )
                    SongPlaybackReadoutBadge(
                        clock: playbackClock,
                        loopSingleBar: loopSingleBar
                    )
                    Spacer(minLength: 6)
                    loopModeToggle
                    studioBpmStepper
                    wavExportButton
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        SongPlayTransportButton(
                            clock: playbackClock,
                            onStart: {
                                playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                            }
                        )
                        SongPlaybackReadoutBadge(
                            clock: playbackClock,
                            loopSingleBar: loopSingleBar
                        )
                        Spacer(minLength: 0)
                        wavExportButton
                    }
                    HStack(spacing: 8) {
                        loopModeToggle
                        Spacer(minLength: 4)
                        studioBpmStepper
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var songTitleGroup: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(activeStarter.songTitle)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Text(isUserEdited ? "已编修 · \(selectedScale.displayName)" : activeStarter.songSubtitle)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    private var starterSwitcherStrip: some View {
        HStack(spacing: 8) {
            // 3 Persistent Draft Slots (曲目 1 / 曲目 2 / 曲目 3) backed by `store.strudelStudioSlotsJSON`
            HStack(spacing: 2) {
                ForEach(StudioDraftSlot.allCases) { slot in
                    let isSelected = activeSlot == slot
                    let hasSaved = store.strudelStudioSlotsJSON[slot.rawValue] != nil
                    Button {
                        selectOrLoadSlot(slot)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(hasSaved ? palette.verified : palette.mutedInk.opacity(0.32))
                                .frame(width: 5.5, height: 5.5)
                            Text(slot.title)
                                .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .frame(minHeight: 32)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .contextMenu {
                        Button {
                            saveCurrentToSlot(slot)
                        } label: {
                            Label("保存当前编曲至\(slot.title)", systemImage: "square.and.arrow.down")
                        }
                        if hasSaved {
                            Button(role: .destructive) {
                                StudioHaptics.tap()
                                pendingClearSlot = slot
                            } label: {
                                Label("清空\(slot.title)", systemImage: "trash")
                            }
                        }
                    }
                    .accessibilityLabel("\(slot.title)\(hasSaved ? "，已保存草稿" : "，空槽位")")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                Button {
                    saveCurrentToSlot(activeSlot)
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 30, height: 32)
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("保存当前曲目到\(activeSlot.title)")
            }
            .padding(3)
            .background(Capsule(style: .continuous).fill(palette.linen))
            .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))

            // Compact Musical Template Menu (4 Curated Presets + Default & Blank)
            Menu {
                Section("精选音乐模板") {
                    ForEach(StudioSongStarter.curatedTemplates) { starter in
                        Button {
                            loadStarter(starter)
                        } label: {
                            Label(
                                starter.pickerLabel,
                                systemImage: (activeStarter == starter && !isUserEdited) ? "checkmark" : "music.note"
                            )
                        }
                    }
                }
                Divider()
                Button {
                    loadStarter(.preludeDMinor)
                } label: {
                    Label(StudioSongStarter.preludeDMinor.pickerLabel, systemImage: "sparkles")
                }
                Button {
                    loadStarter(.blankCanvas)
                } label: {
                    Label(StudioSongStarter.blankCanvas.pickerLabel, systemImage: "square.dashed")
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "music.note.list")
                        .font(.caption.weight(.semibold))
                    Text("模板")
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.mutedInk)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Capsule(style: .continuous).fill(palette.elevatedSurface))
                .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.75))
            }
            .accessibilityIdentifier("strudel_template_menu")
            .accessibilityLabel("切换音乐模板")
        }
    }

    private var wavExportButton: some View {
        Button {
            exportWAVOffline()
        } label: {
            HStack(spacing: 5) {
                if isRenderingWAV {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                Text(isRenderingWAV ? "渲染中" : "导出 WAV")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        .disabled(isRenderingWAV)
        .accessibilityIdentifier("strudel_export_wav_button")
        .accessibilityLabel("离线渲染并导出 4 小节 WAV 音频")
    }

    private var loopModeToggle: some View {
        StudioLiquidSegmentedControl(
            options: StrudelStudioLoopMode.allCases,
            selection: loopSingleBar ? .singleBar : .fullSong,
            style: .compact,
            accessibilityTitle: "播放循环模式",
            title: \.title,
            accessibilityId: { mode in
                mode == .fullSong ? "strudel_loop_full" : "strudel_loop_single"
            },
            onSelect: { newMode in
                let targetSingleBar = (newMode == .singleBar)
                guard loopSingleBar != targetSingleBar else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    loopSingleBar = targetSingleBar
                }
            }
        )
    }

    private var studioBpmStepper: some View {
        HStack(spacing: 1) {
            ForEach(Self.bpmPresets, id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: 38, minHeight: 36)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .padding(.vertical, 2)
        .padding(.leading, 2)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    // MARK: Section 2 — 4-Bar Arrangement Timeline & Scale / Creative Bar Actions

    private var arrangementAndScaleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 4 Arrangement Bar Cards
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { barIdx in
                    barArrangementCard(barIndex: barIdx)
                }
            }

            // Scale Picker + Per-Bar Creative Actions (deterministic width branch, zero ViewThatFits)
            if isWideLandscape {
                HStack(alignment: .center, spacing: 10) {
                    scalePickerContent
                    Spacer(minLength: 6)
                    barCreativeActionsContent
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        scalePickerContent
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        barCreativeActionsContent
                    }
                }
            }
        }
    }

    private func barArrangementCard(barIndex: Int) -> some View {
        let isEditing = editingBarIndex == barIndex
        let bar = bars[barIndex]
        let sectionTag = StudioSongTemplates.barSectionTags[barIndex]
        let isReversedBar = hasEvery2Rev && (barIndex % 2 == 1)

        return Button {
            guard editingBarIndex != barIndex else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                editingBarIndex = barIndex
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Text("Bar \(barIndex + 1)")
                        .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isEditing ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(isReversedBar ? "rev" : sectionTag)
                        .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(isReversedBar ? palette.tintedSelectionInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 2)

                    SongBarPlayingBeacon(clock: playbackClock, barIndex: barIndex)
                }

                // Mini 5-instrument activity strip (instant visual song structure map)
                HStack(spacing: 3) {
                    ForEach(StudioInstrument.allCases) { inst in
                        let hasNotes = !bar[inst].isEmpty
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(hasNotes ? inst.accentColor(in: palette) : palette.linen)
                            .frame(height: 4)
                            .opacity(hasNotes ? (isAudibleInMixer(inst) ? 0.92 : 0.25) : 0.7)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isEditing ? palette.tintedSelectionFill : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isEditing ? palette.tintedSelectionBorder : palette.hairline,
                        lineWidth: isEditing ? 1.0 : 0.7
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityLabel("小节 Bar \(barIndex + 1) \(sectionTag)，共 \(bar.totalNoteCount) 个音符")
        .accessibilityAddTraits(isEditing ? .isSelected : [])
    }

    private var scalePickerContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "music.quarternote.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 2)
                .accessibilityHidden(true)

            ForEach(StudioMusicalScale.allCases) { scale in
                let isSelected = selectedScale == scale
                Button {
                    guard selectedScale != scale else { return }
                    StudioHaptics.selection()
                    selectedScale = scale
                } label: {
                    Text(scale.displayName)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.7
                                )
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("切换音阶 \(scale.displayName)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var barCreativeActionsContent: some View {
        HStack(spacing: 6) {
            Button {
                copyCurrentBarToNext()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right.doc.on.clipboard")
                        .font(.caption2.weight(.semibold))
                    Text("复制到下节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("复制当前小节到下一节")

            Button {
                clearCurrentBar()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "eraser")
                        .font(.caption2.weight(.semibold))
                    Text("清空本节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("清空当前小节全部乐器")

            StudioResetButton(
                title: "重置默认模板",
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置默认示范曲模板"
            ) {
                loadStarter(.preludeDMinor, fireHaptics: false)
            }

            Button {
                StudioHaptics.tap()
                showClearWholeSongConfirmation = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.caption2.weight(.semibold))
                    Text("清空整曲")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.vermilion))
            .accessibilityLabel("清空整首 4 小节曲目")
        }
    }

    // MARK: Section 3 — 5-Instrument Track Mixer Bar

    private func trackMixerSection(activeBar: StudioSongBar) -> some View {
        let isCompactWidth = playgroundWidth > 0 && playgroundWidth < 720

        return Group {
            if isCompactWidth {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StudioInstrument.allCases) { inst in
                            mixerChannelCard(instrument: inst, bar: activeBar)
                                .frame(width: 146)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(StudioInstrument.allCases) { inst in
                        mixerChannelCard(instrument: inst, bar: activeBar)
                    }
                }
            }
        }
    }

    private func mixerChannelCard(instrument: StudioInstrument, bar: StudioSongBar) -> some View {
        let isSelected = selectedInstrument == instrument
        let isMuted = mutedInstruments.contains(instrument)
        let isSoloed = soloedInstruments.contains(instrument)
        let isAudible = isAudibleInMixer(instrument)
        let barCount = bar[instrument].noteCount
        let songHasNotes = bars.contains { !$0[instrument].isEmpty }
        let toneColor = instrument.accentColor(in: palette)

        return VStack(alignment: .leading, spacing: 8) {
            // Primary select area
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    selectedInstrument = instrument
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(songHasNotes ? toneColor : palette.hairline)
                        .frame(width: 7, height: 7)
                        .opacity(isAudible ? 1.0 : 0.30)

                    Text(instrument.shortName)
                        .font(EditorialFonts.scaled(13.5, weight: isSelected ? .bold : .semibold, scale: fontScale))
                        .foregroundStyle(isSelected ? toneColor : palette.ink)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text(barCount > 0 ? "\(barCount)" : "·")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(barCount > 0 ? (isSelected ? toneColor : palette.secondaryInk) : palette.mutedInk)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(instrument.fullName)，当前小节 \(barCount) 个音符")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            // Mute (M) & Solo (S) micro-mixer controls
            HStack(spacing: 5) {
                Text(instrument.codeName)
                    .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Button {
                    toggleMute(instrument)
                } label: {
                    Text("M")
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isMuted ? palette.accentForeground : palette.secondaryInk)
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isMuted ? palette.vermilion : palette.linen)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel(isMuted ? "取消静音 \(instrument.shortName)" : "静音 \(instrument.shortName)")

                Button {
                    toggleSolo(instrument)
                } label: {
                    Text("S")
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isSoloed ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isSoloed ? palette.tintedSelectionFill : palette.linen)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(isSoloed ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel(isSoloed ? "取消独奏 \(instrument.shortName)" : "独奏 \(instrument.shortName)")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? toneColor.opacity(palette.isDark ? 0.16 : 0.09) : palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(isSelected ? toneColor : palette.hairline, lineWidth: isSelected ? 1.25 : 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        .opacity(isAudible ? 1.0 : 0.56)
    }

    // MARK: Section 4 — 120fps Single-Canvas Piano Roll / Drum Sequencer

    private func sequencerStageSection(
        activePattern: StudioTrackPattern,
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>]
    ) -> some View {
        let isReversedActiveBar = hasEvery2Rev && (editingBarIndex % 2 == 1)

        return VStack(alignment: .leading, spacing: 8) {
            // Crisp sequencer header bar
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(selectedInstrument.accentColor(in: palette))
                    .frame(width: 8, height: 8)

                Text("Bar \(editingBarIndex + 1) · \(selectedInstrument.fullName)")
                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if isReversedActiveBar {
                    EditorialBadge("every 2 rev 倒序播放", tone: .accent)
                } else if hasArp && selectedInstrument.isMelodic {
                    EditorialBadge("arp 琶音展开中", tone: .verified)
                }

                Spacer(minLength: 6)

                if !activePattern.isEmpty {
                    Button {
                        clearCurrentTrackInBar()
                    } label: {
                        Text("清本轨")
                            .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                    .accessibilityLabel("清空当前小节的\(selectedInstrument.shortName)音轨")
                }
            }

            // Unified GPU Piano Roll / Drum Grid Canvas + Isolated 120fps Playhead Overlay
            SongSequencerStage(
                instrument: selectedInstrument,
                scale: selectedScale,
                transposeSemitones: transposeSemitones,
                baseSteps: activePattern.steps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                editingBarIndex: editingBarIndex,
                playbackClock: playbackClock,
                onSetCell: { step, rowValue, active in
                    setNote(step: step, rowValue: rowValue, active: active)
                },
                onToggleCell: { step, rowValue in
                    toggleNote(step: step, rowValue: rowValue)
                }
            )
        }
    }

    // MARK: Section 5 — Pure-Function Song Combinators & Live Haskell/Strudel Code

    private var combinatorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数编曲变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                if !activeTransforms.isEmpty {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            activeTransforms.removeAll()
                        }
                    } label: {
                        Text("清空变换")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                }
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StudioSongTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)
                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.chineseCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk.opacity(0.82) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isActive ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isActive ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isActive ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数编曲变换 \(transform.haskellCode) \(transform.chineseCaption)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    private var strudelCodeWellSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stack :: [Pattern a] -> Pattern a")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            VStack(alignment: .leading, spacing: 6) {
                if highlightedStrudelCode.characters.isEmpty {
                    Text(generatedStrudelHaskellCode)
                        .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(highlightedStrudelCode)
                        .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    // MARK: Pure Code Generation & Song Editing Logic

    private var generatedStrudelHaskellCode: String {
        let effectiveBpm = activeTransforms.contains(.halfTime) ? bpm / 2 : bpm
        var lines: [String] = []
        lines.append("-- \(activeStarter.songTitle) · \(selectedScale.displayName) · \(effectiveBpm) BPM")
        lines.append("song :: Pattern ControlMap")

        let headerPrefix: String
        if activeTransforms.isEmpty {
            headerPrefix = "song = stack"
        } else {
            let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
            headerPrefix = "song = \(chain) $ stack"
        }
        lines.append(headerPrefix)

        for (idx, instrument) in StudioInstrument.allCases.enumerated() {
            let prefix = idx == 0 ? "  [ " : "  , "
            let barPatterns = bars.map { bar in
                formatBarPattern(bar[instrument], instrument: instrument)
            }
            let combinedBars = "<\(barPatterns.joined(separator: " "))>"
            let fnName = instrument.isMelodic ? "note" : "s"
            let muteTag: String = {
                if !soloedInstruments.isEmpty {
                    return soloedInstruments.contains(instrument) ? " -- solo" : " -- dimmed"
                }
                return mutedInstruments.contains(instrument) ? " -- muted" : ""
            }()
            lines.append("\(prefix)\(fnName) \"\(combinedBars)\" # s \"\(instrument.codeName)\"\(muteTag)")
        }
        lines.append("  ]")
        return lines.joined(separator: "\n")
    }

    private func formatBarPattern(_ pattern: StudioTrackPattern, instrument: StudioInstrument) -> String {
        guard !pattern.isEmpty else { return "~" }

        var tokens: [String] = []
        for step in 0..<16 {
            let cell = pattern.steps[step]
            guard !cell.isEmpty else { continue }
            if instrument.isMelodic {
                let sorted = cell.sorted().map { degree in
                    selectedScale.strudelNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
                }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            } else {
                let sorted = cell.sorted().compactMap { StudioDrumVoice(rawValue: $0)?.codeLabel }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else if !sorted.isEmpty {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            }
        }
        guard !tokens.isEmpty else { return "~" }
        let condensed = tokens.prefix(6).joined(separator: " ")
        let suffix = tokens.count > 6 ? " .." : ""
        return "[\(condensed)\(suffix)]"
    }

    private func computeHarmonicGhostSteps(in bar: StudioSongBar, excluding instrument: StudioInstrument) -> [Set<Int>] {
        guard instrument.isMelodic else { return Array(repeating: [], count: 16) }
        var ghosts = Array(repeating: Set<Int>(), count: 16)
        for other in StudioInstrument.allCases where other.isMelodic && other != instrument {
            guard isAudibleInMixer(other) else { continue }
            let otherPattern = bar[other]
            for step in 0..<16 {
                ghosts[step].formUnion(otherPattern.steps[step])
            }
        }
        return ghosts
    }

    private func isAudibleInMixer(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    private func syncClockSnapshot() {
        playbackClock.sync(
            StudioPlaybackSnapshot(
                bars: bars,
                scale: selectedScale,
                bpm: bpm,
                mutedInstruments: mutedInstruments,
                soloedInstruments: soloedInstruments,
                activeTransforms: activeTransforms,
                loopSingleBar: loopSingleBar,
                focusedBarIndex: editingBarIndex
            )
        )
    }

    private func toggleNote(step: Int, rowValue: Int) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let inserted = bars[editingBarIndex][selectedInstrument].toggle(step: step, value: rowValue)
        isUserEdited = true
        StudioHaptics.tap()
        if inserted {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func setNote(step: Int, rowValue: Int, active: Bool) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let changed = bars[editingBarIndex][selectedInstrument].set(step: step, value: rowValue, active: active)
        guard changed else { return }
        isUserEdited = true
        StudioHaptics.selection()
        if active {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func toggleMute(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if mutedInstruments.contains(instrument) {
            mutedInstruments.remove(instrument)
        } else {
            mutedInstruments.insert(instrument)
            soloedInstruments.remove(instrument)
        }
    }

    private func toggleSolo(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if soloedInstruments.contains(instrument) {
            soloedInstruments.remove(instrument)
        } else {
            soloedInstruments.insert(instrument)
            mutedInstruments.remove(instrument)
        }
    }

    private func toggleTransform(_ transform: StudioSongTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let idx = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: idx)
            } else {
                activeTransforms.append(transform)
            }
        }
    }

    private func copyCurrentBarToNext() {
        let nextBar = (editingBarIndex + 1) % 4
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars[nextBar] = bars[editingBarIndex]
            editingBarIndex = nextBar
            isUserEdited = true
        }
        store.showHud(
            icon: "arrow.right.doc.on.clipboard",
            message: "已将 Bar \(nextBar == 0 ? 4 : nextBar) 复制到 Bar \(nextBar + 1)",
            tone: .accent
        )
    }

    private func clearCurrentBar() {
        StudioHaptics.tap()
        bars[editingBarIndex] = .empty
        isUserEdited = true
        store.showHud(icon: "eraser", message: "已清空 Bar \(editingBarIndex + 1)", tone: .neutral)
    }

    private func clearCurrentTrackInBar() {
        StudioHaptics.tap()
        bars[editingBarIndex][selectedInstrument] = .empty
        isUserEdited = true
    }

    private func clearWholeSong() {
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars = StudioSongTemplates.blankCanvas
            activeStarter = .blankCanvas
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            activeTransforms.removeAll()
            editingBarIndex = 0
        }
        store.showHud(icon: "sparkles", message: "已清空整曲，自由从零编曲", tone: .neutral)
    }

    private func loadStarter(_ starter: StudioSongStarter, fireHaptics: Bool = true) {
        if fireHaptics {
            StudioHaptics.impact()
        }
        if starter == .preludeDMinor {
            // Resetting to the default 《λ 晨光回响》 template immediately clears any saved custom draft
            draftSaveTask?.cancel()
            draftSaveTask = nil
            lastPersistedDraftJSON = nil
            store.saveStrudelStudioDraft(nil)
        }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            activeStarter = starter
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            bars = StudioSongTemplates.bars(for: starter)
            selectedScale = starter.defaultScale
            bpm = starter.defaultBpm
            activeTransforms = starter.defaultTransforms
            switch starter {
            case .preludeDMinor:
                editingBarIndex = 2
                selectedInstrument = .lead
                loopSingleBar = false
            case .euclideanMinimal:
                editingBarIndex = 0
                selectedInstrument = .drums
            case .ambientPolyphony:
                editingBarIndex = 0
                selectedInstrument = .pad
            case .acidBass:
                editingBarIndex = 0
                selectedInstrument = .bass
            case .chiptuneArp:
                editingBarIndex = 0
                selectedInstrument = .lead
            case .blankCanvas:
                editingBarIndex = 0
                selectedInstrument = .piano
            }
        }
        store.showHud(icon: "music.note.list", message: "已加载 \(starter.songTitle)", tone: .accent)
    }

    private func selectOrLoadSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.selection()
        activeSlot = slot
        guard let savedJSON = store.strudelStudioSlotsJSON[slot.rawValue],
              !savedJSON.isEmpty else {
            store.showHud(icon: "tray", message: "\(slot.title) 为空 · 点右侧图标保存", tone: .neutral)
            return
        }
        if applyDraftJSON(savedJSON) {
            store.showHud(icon: "music.note", message: "已载入 \(slot.title)", tone: .accent)
        }
    }

    private func saveCurrentToSlot(_ slot: StudioDraftSlot) {
        guard let json = encodeCurrentDraftJSON() else { return }
        StudioHaptics.success()
        activeSlot = slot
        store.saveStrudelStudioSlot(json, forSlot: slot.rawValue)
        store.showHud(icon: "checkmark.circle.fill", message: "已保存至 \(slot.title)", tone: .accent)
    }

    private func clearSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.tap()
        store.saveStrudelStudioSlot(nil, forSlot: slot.rawValue)
        store.showHud(icon: "trash", message: "已清空 \(slot.title)", tone: .neutral)
    }

    private func exportWAVOffline() {
        guard !isRenderingWAV else { return }
        StudioHaptics.impact()
        isRenderingWAV = true

        let snapshot = StudioPlaybackSnapshot(
            bars: bars,
            scale: selectedScale,
            bpm: bpm,
            mutedInstruments: mutedInstruments,
            soloedInstruments: soloedInstruments,
            activeTransforms: activeTransforms,
            loopSingleBar: false,
            focusedBarIndex: 0
        )
        let slug = activeStarter.rawValue

        wavExportTask?.cancel()
        wavExportTask = Task {
            do {
                let fileURL = try await Task.detached(priority: .userInitiated) {
                    try StrudelOfflineWAVRenderer.render4BarWAV(snapshot: snapshot, titleSlug: slug)
                }.value
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    isRenderingWAV = false
                    exportedWAVItem = StudioExportedWAVItem(url: fileURL)
                }
            } catch {
                await MainActor.run {
                    isRenderingWAV = false
                    store.showHud(icon: "exclamationmark.triangle", message: "WAV 导出失败", tone: .neutral)
                }
            }
        }
    }

    // MARK: Debounced Cache-Safe Syntax Highlighting & Local Draft Persistence

    private var isPristineDefaultTemplate: Bool {
        !isUserEdited
            && activeStarter == .preludeDMinor
            && bars == StudioSongTemplates.preludeDMinor
            && selectedScale == .dMinorPentatonic
            && bpm == 104
            && mutedInstruments.isEmpty
            && soloedInstruments.isEmpty
            && activeTransforms.isEmpty
            && selectedInstrument == .lead
            && !loopSingleBar
    }

    private func scheduleCodeHighlightUpdate(immediate: Bool = false) {
        highlightDebounceTask?.cancel()
        let code = generatedStrudelHaskellCode
        highlightDebounceTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled else { return }
            }
            let rendered = await Task.detached(priority: .userInitiated) {
                HaskellSyntaxHighlighter.highlight(
                    code,
                    onDarkWell: true
                )
            }.value
            guard !Task.isCancelled else { return }
            highlightedStrudelCode = rendered
        }
    }

    private func encodeCurrentDraftJSON() -> String? {
        let draft = StrudelSongStudioDraft(
            bpm: bpm,
            bars: bars,
            mutedInstruments: mutedInstruments.map(\.rawValue).sorted(),
            soloedInstruments: soloedInstruments.map(\.rawValue).sorted(),
            selectedInstrument: selectedInstrument.rawValue,
            selectedScale: selectedScale.rawValue,
            activeStarter: activeStarter.rawValue,
            activeTransforms: activeTransforms.map(\.rawValue),
            editingBarIndex: editingBarIndex,
            loopSingleBar: loopSingleBar,
            isUserEdited: isUserEdited
        )
        guard let data = try? JSONEncoder().encode(draft) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private struct SanitizedStudioDraft: Sendable {
        let bars: [StudioSongBar]
        let bpm: Int
        let muted: Set<StudioInstrument>
        let soloed: Set<StudioInstrument>
        let instrument: StudioInstrument
        let scale: StudioMusicalScale
        let starter: StudioSongStarter
        let transforms: [StudioSongTransform]
        let editingBarIndex: Int
        let loopSingleBar: Bool
        let isUserEdited: Bool
    }

    nonisolated private static func decodeAndSanitizeDraft(from json: String) -> SanitizedStudioDraft? {
        guard let data = json.data(using: .utf8),
              let draft = try? JSONDecoder().decode(StrudelSongStudioDraft.self, from: data),
              !draft.bars.isEmpty else {
            return nil
        }

        // Defensively normalize bars to 4 sanitized bars so corrupt or partial JSON can never crash
        let normalizedBars: [StudioSongBar] = (0..<4).map { idx in
            guard draft.bars.indices.contains(idx) else { return .empty }
            return Self.sanitizedBar(draft.bars[idx])
        }
        return SanitizedStudioDraft(
            bars: normalizedBars,
            bpm: min(max(draft.bpm, 60), 200),
            muted: Set(draft.mutedInstruments.compactMap(StudioInstrument.init(rawValue:))),
            soloed: Set(draft.soloedInstruments.compactMap(StudioInstrument.init(rawValue:))),
            instrument: StudioInstrument(rawValue: draft.selectedInstrument) ?? .lead,
            scale: StudioMusicalScale(rawValue: draft.selectedScale) ?? .dMinorPentatonic,
            starter: StudioSongStarter.fromStored(draft.activeStarter),
            transforms: draft.activeTransforms.compactMap(StudioSongTransform.init(rawValue:)),
            editingBarIndex: min(max(draft.editingBarIndex, 0), 3),
            loopSingleBar: draft.loopSingleBar,
            isUserEdited: draft.isUserEdited
        )
    }

    private func applyDecodedDraft(_ decoded: SanitizedStudioDraft, rawJSON: String) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            bars = decoded.bars
            bpm = decoded.bpm
            mutedInstruments = decoded.muted
            soloedInstruments = decoded.soloed
            selectedInstrument = decoded.instrument
            selectedScale = decoded.scale
            activeStarter = decoded.starter
            activeTransforms = decoded.transforms
            editingBarIndex = decoded.editingBarIndex
            loopSingleBar = decoded.loopSingleBar
            isUserEdited = decoded.isUserEdited
        }
        lastPersistedDraftJSON = rawJSON
    }

    @discardableResult
    private func applyDraftJSON(_ json: String) -> Bool {
        guard let decoded = Self.decodeAndSanitizeDraft(from: json) else {
            return false
        }
        applyDecodedDraft(decoded, rawJSON: json)
        scheduleCodeHighlightUpdate(immediate: true)
        return true
    }

    nonisolated private static func sanitizedBar(_ bar: StudioSongBar) -> StudioSongBar {
        func clampPattern(_ pattern: StudioTrackPattern, maxExclusive: Int) -> StudioTrackPattern {
            let clamped = pattern.steps.map { stepSet in
                stepSet.filter { $0 >= 0 && $0 < maxExclusive }
            }
            return StudioTrackPattern(steps: clamped)
        }
        return StudioSongBar(
            lead: clampPattern(bar.lead, maxExclusive: 8),
            piano: clampPattern(bar.piano, maxExclusive: 8),
            bass: clampPattern(bar.bass, maxExclusive: 8),
            pad: clampPattern(bar.pad, maxExclusive: 8),
            drums: clampPattern(bar.drums, maxExclusive: StudioDrumVoice.allCases.count)
        )
    }

    private func scheduleDraftSave() {
        guard didRestoreDraft else { return }
        if isPristineDefaultTemplate && store.strudelStudioDraftJSON == nil {
            draftSaveTask?.cancel()
            draftSaveTask = nil
            return
        }
        draftSaveTask?.cancel()
        draftSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            draftSaveTask = nil
            persistDraftNow()
        }
    }

    private func flushPendingDraftSave() {
        guard draftSaveTask != nil else { return }
        draftSaveTask?.cancel()
        draftSaveTask = nil
        persistDraftNow()
    }

    private func persistDraftNow() {
        if isPristineDefaultTemplate {
            if store.strudelStudioDraftJSON != nil {
                lastPersistedDraftJSON = nil
                store.saveStrudelStudioDraft(nil)
            }
            return
        }
        guard let json = encodeCurrentDraftJSON(), json != lastPersistedDraftJSON else { return }
        lastPersistedDraftJSON = json
        store.saveStrudelStudioDraft(json)
    }
}

// MARK: - Isolated 120fps Leaf Views (Observe ONLY SongPlaybackClock)

private struct SongPlayTransportButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let onStart: () -> Void

    var body: some View {
        let isPlaying = clock.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                clock.stop()
            } else {
                StudioHaptics.impact()
                onStart()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听整曲")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止试听" : "开始试听整曲")
    }
}

private struct SongPlaybackReadoutBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let loopSingleBar: Bool

    var body: some View {
        let isPlaying = clock.isPlaying
        let barNum = clock.currentBar + 1
        let stepNum = clock.currentStep + 1

        HStack(spacing: 6) {
            Circle()
                .fill(isPlaying ? palette.verified : palette.mutedInk.opacity(0.45))
                .frame(width: 6.5, height: 6.5)

            Text(
                isPlaying
                    ? String(format: "BAR %d · %02d/16", barNum, stepNum)
                    : (loopSingleBar ? "READY · 单节" : "READY · 4 小节")
            )
            .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
            .foregroundStyle(isPlaying ? palette.ink : palette.secondaryInk)
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(isPlaying ? palette.verified.opacity(0.42) : palette.hairline, lineWidth: 0.7)
        )
    }
}

private struct SongBarPlayingBeacon: View {
    @Environment(\.editorialPalette) private var palette

    let clock: SongPlaybackClock
    let barIndex: Int

    var body: some View {
        let isActiveBar = clock.isPlaying && clock.currentBar == barIndex
        Circle()
            .fill(isActiveBar ? palette.verified : Color.clear)
            .frame(width: 6, height: 6)
            .overlay(
                Circle()
                    .strokeBorder(isActiveBar ? palette.verified.opacity(0.35) : Color.clear, lineWidth: 3)
                    .frame(width: 11, height: 11)
            )
    }
}

// MARK: - 120fps Single-Canvas Interactive Note Sequencer (`SongSequencerStage`)

private struct SongSequencerGeometry {
    let rulerWidth: CGFloat
    let headerHeight: CGFloat
    let gridRect: CGRect
    let rowCount: Int
    let stepWidth: CGFloat
    let rowHeight: CGFloat

    init(size: CGSize, isMelodic: Bool) {
        self.rulerWidth = isMelodic ? 58 : 74
        self.headerHeight = 22
        self.rowCount = isMelodic ? 8 : StudioDrumVoice.allCases.count
        let rightPad: CGFloat = 8
        let bottomPad: CGFloat = 6
        let gridW = max(16, size.width - rulerWidth - rightPad)
        let gridH = max(16, size.height - headerHeight - bottomPad)
        self.gridRect = CGRect(x: rulerWidth, y: headerHeight, width: gridW, height: gridH)
        self.stepWidth = gridW / 16.0
        self.rowHeight = gridH / CGFloat(rowCount)
    }

    func cell(at point: CGPoint, isMelodic: Bool) -> (step: Int, rowValue: Int)? {
        guard gridRect.contains(point) else { return nil }
        let step = min(max(Int((point.x - gridRect.minX) / stepWidth), 0), 15)
        let visualRow = min(max(Int((point.y - gridRect.minY) / rowHeight), 0), rowCount - 1)
        // Melodic piano roll places highest pitch (degree 7) at visualRow 0, lowest (degree 0) at bottom
        let rowValue = isMelodic ? (rowCount - 1 - visualRow) : visualRow
        return (step, rowValue)
    }

    func visualRow(forRowValue rowValue: Int, isMelodic: Bool) -> Int {
        isMelodic ? (rowCount - 1 - rowValue) : rowValue
    }

    func cellRect(step: Int, visualRow: Int) -> CGRect {
        CGRect(
            x: gridRect.minX + CGFloat(step) * stepWidth,
            y: gridRect.minY + CGFloat(visualRow) * rowHeight,
            width: stepWidth,
            height: rowHeight
        )
    }
}

private struct SongSequencerStage: View {
    private enum BrushDragIntent {
        case undecided
        case painting
        case verticalScroll
    }

    @Environment(\.editorialPalette) private var palette

    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let editingBarIndex: Int
    let playbackClock: SongPlaybackClock
    let onSetCell: (Int, Int, Bool) -> Void
    let onToggleCell: (Int, Int) -> Void

    @State private var canvasSize: CGSize = CGSize(width: 720, height: 304)
    @State private var dragIntent: BrushDragIntent = .undecided
    @State private var dragPaintTargetState: Bool = true
    @State private var lastDraggedKey: Int = -1
    @State private var lastDragPaintEndUptime: TimeInterval = 0

    private var stageHeight: CGFloat {
        instrument.isMelodic ? 304 : 226
    }

    var body: some View {
        ZStack {
            // Layer 1: Static / Edit-Driven Note Matrix Canvas (ZERO dependency on playbackClock!)
            SongSequencerNotesCanvas(
                instrument: instrument,
                scale: scale,
                transposeSemitones: transposeSemitones,
                baseSteps: baseSteps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                palette: palette
            )
            .allowsHitTesting(false)

            // Layer 2: Isolated 120fps Playhead Overlay (observes ONLY playbackClock!)
            SongPlayheadCanvas(
                clock: playbackClock,
                editingBarIndex: editingBarIndex,
                instrument: instrument,
                activeSteps: hasArp && instrument.isMelodic
                    ? zip(arpPrimarySteps, arpEchoSteps).map { $0.union($1) }
                    : baseSteps,
                palette: palette
            )
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { proxy in
            let w = proxy.size.width.isFinite ? proxy.size.width.rounded() : 720
            let h = proxy.size.height.isFinite ? proxy.size.height.rounded() : 304
            return CGSize(width: max(w, 64), height: max(h, 64))
        } action: { newSize in
            if canvasSize != newSize {
                canvasSize = newSize
            }
        }
        .simultaneousGesture(
            SpatialTapGesture()
                .onEnded { tap in
                    guard dragIntent != .painting else { return }
                    guard ProcessInfo.processInfo.systemUptime - lastDragPaintEndUptime > 0.14 else { return }
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    guard let hit = geo.cell(at: tap.location, isMelodic: instrument.isMelodic) else { return }
                    onToggleCell(hit.step, hit.rowValue)
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { gesture in
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    if dragIntent == .undecided {
                        let dx = abs(gesture.translation.width)
                        let dy = abs(gesture.translation.height)
                        if dy > dx * 1.45 && dy > 10 {
                            dragIntent = .verticalScroll
                            return
                        }
                        if dx >= 8 || (dx >= 4 && dy >= 4) {
                            dragIntent = .painting
                            if let startHit = geo.cell(at: gesture.startLocation, isMelodic: instrument.isMelodic) {
                                let alreadyActive = baseSteps[startHit.step].contains(startHit.rowValue)
                                dragPaintTargetState = !alreadyActive
                                let key = startHit.step * 16 + startHit.rowValue
                                lastDraggedKey = key
                                onSetCell(startHit.step, startHit.rowValue, dragPaintTargetState)
                            } else {
                                dragPaintTargetState = true
                            }
                        } else {
                            return
                        }
                    }

                    guard dragIntent == .painting else { return }
                    guard let hit = geo.cell(at: gesture.location, isMelodic: instrument.isMelodic) else { return }
                    let key = hit.step * 16 + hit.rowValue
                    guard key != lastDraggedKey else { return }
                    lastDraggedKey = key
                    onSetCell(hit.step, hit.rowValue, dragPaintTargetState)
                }
                .onEnded { _ in
                    if dragIntent == .painting {
                        lastDragPaintEndUptime = ProcessInfo.processInfo.systemUptime
                    }
                    dragIntent = .undecided
                    lastDraggedKey = -1
                }
        )
        .accessibilityIdentifier("song_sequencer_canvas")
        .accessibilityLabel("\(instrument.fullName) 16 步交互式音序画布，轻点或滑动绘制音符")
    }
}

/// GPU-backed architectural note grid canvas (ZERO observation of playback clock).
private struct SongSequencerNotesCanvas: View {
    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let palette: EditorialPalette

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else { return }
            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)
            let accent = instrument.accentColor(in: palette)

            drawRulerAndBeatBackdrop(in: &context, size: size, geo: geo)
            drawRowBandsAndLabels(in: &context, size: size, geo: geo, accent: accent)
            drawStepGridAndNumerals(in: &context, geo: geo)
            drawGhostAndArpEchoNotes(in: &context, geo: geo, accent: accent)
            drawActiveNoteCapsules(in: &context, geo: geo, accent: accent)
        }
    }

    private func drawRulerAndBeatBackdrop(
        in context: inout GraphicsContext,
        size: CGSize,
        geo: SongSequencerGeometry
    ) {
        let rulerBg = CGRect(x: 0, y: 0, width: geo.rulerWidth, height: size.height)
        context.fill(Path(rulerBg), with: .color(palette.linen.opacity(palette.isDark ? 0.48 : 0.55)))

        let headerRect = CGRect(x: geo.rulerWidth, y: 0, width: size.width - geo.rulerWidth, height: geo.headerHeight)
        context.fill(Path(headerRect), with: .color(palette.linen.opacity(palette.isDark ? 0.30 : 0.36)))

        for beat in 0..<4 where beat % 2 == 1 {
            let beatRect = CGRect(
                x: geo.gridRect.minX + CGFloat(beat * 4) * geo.stepWidth,
                y: geo.gridRect.minY,
                width: geo.stepWidth * 4.0,
                height: geo.gridRect.height
            )
            context.fill(Path(beatRect), with: .color(palette.linen.opacity(palette.isDark ? 0.24 : 0.30)))
        }
    }

    private func drawRowBandsAndLabels(
        in context: inout GraphicsContext,
        size: CGSize,
        geo: SongSequencerGeometry,
        accent: Color
    ) {
        for visualRow in 0..<geo.rowCount {
            let y = geo.gridRect.minY + CGFloat(visualRow) * geo.rowHeight
            let rowValue = instrument.isMelodic ? (geo.rowCount - 1 - visualRow) : visualRow

            let isRootRow = instrument.isMelodic && scale.semitoneIntervals.indices.contains(rowValue)
                && (scale.semitoneIntervals[rowValue] % 12 == 0)
            if isRootRow {
                let rootBand = CGRect(x: geo.gridRect.minX, y: y, width: geo.gridRect.width, height: geo.rowHeight)
                context.fill(Path(rootBand), with: .color(accent.opacity(palette.isDark ? 0.05 : 0.035)))
            }

            var hLine = Path()
            hLine.move(to: CGPoint(x: 0, y: y))
            hLine.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(hLine, with: .color(palette.hairline.opacity(0.85)), style: StrokeStyle(lineWidth: 0.6))

            let labelText: String
            if instrument.isMelodic {
                labelText = scale.displayLabel(
                    forDegree: rowValue,
                    instrument: instrument,
                    transposeSemitones: transposeSemitones
                )
            } else {
                labelText = (StudioDrumVoice(rawValue: rowValue) ?? .kick).rowLabel
            }

            let resolvedText = Text(labelText)
                .font(.system(size: instrument.isMelodic ? 11 : 10.5, weight: isRootRow ? .bold : .medium, design: .monospaced))
                .foregroundStyle(isRootRow ? palette.ink : palette.secondaryInk)

            context.draw(
                resolvedText,
                at: CGPoint(x: geo.rulerWidth * 0.5, y: y + geo.rowHeight * 0.5),
                anchor: .center
            )
        }
    }

    private func drawStepGridAndNumerals(in context: inout GraphicsContext, geo: SongSequencerGeometry) {
        for step in 0...16 {
            let x = geo.gridRect.minX + CGFloat(step) * geo.stepWidth
            let isBeatBoundary = (step % 4 == 0)
            var vLine = Path()
            vLine.move(to: CGPoint(x: x, y: isBeatBoundary ? 0 : geo.headerHeight))
            vLine.addLine(to: CGPoint(x: x, y: geo.gridRect.maxY))
            context.stroke(
                vLine,
                with: .color(isBeatBoundary ? palette.structuralRule.opacity(0.55) : palette.hairline.opacity(0.75)),
                style: StrokeStyle(lineWidth: isBeatBoundary ? 1.0 : 0.55)
            )

            if step < 16 {
                let centerX = x + geo.stepWidth * 0.5
                let stepLabel = isBeatBoundary ? "\(step / 4 + 1)" : "·"
                let numeral = Text(stepLabel)
                    .font(.system(size: isBeatBoundary ? 10.5 : 9, weight: isBeatBoundary ? .bold : .regular, design: .monospaced).monospacedDigit())
                    .foregroundStyle(isBeatBoundary ? palette.secondaryInk : palette.mutedInk.opacity(0.65))
                context.draw(numeral, at: CGPoint(x: centerX, y: geo.headerHeight * 0.5), anchor: .center)
            }
        }
    }

    private func drawGhostAndArpEchoNotes(
        in context: inout GraphicsContext,
        geo: SongSequencerGeometry,
        accent: Color
    ) {
        guard instrument.isMelodic else { return }

        for step in 0..<16 {
            let ghosts = ghostSteps[step]
            for degree in ghosts {
                let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 4.0, dy: 5.0)
                let capsule = Path(roundedRect: rect, cornerRadius: 4.5, style: .continuous)
                context.fill(capsule, with: .color(palette.secondaryInk.opacity(palette.isDark ? 0.14 : 0.10)))
            }
        }

        if hasArp {
            for step in 0..<16 {
                let echoes = arpEchoSteps[step]
                for degree in echoes {
                    let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                    let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 3.5, dy: 4.0)
                    let capsule = Path(roundedRect: rect, cornerRadius: 6, style: .continuous)
                    context.fill(capsule, with: .color(accent.opacity(palette.isDark ? 0.24 : 0.16)))
                    context.stroke(
                        capsule,
                        with: .color(accent.opacity(0.72)),
                        style: StrokeStyle(lineWidth: 1.1, dash: [3, 2])
                    )
                }
            }
        }
    }

    private func drawActiveNoteCapsules(
        in context: inout GraphicsContext,
        geo: SongSequencerGeometry,
        accent: Color
    ) {
        for step in 0..<16 {
            let activeValues = baseSteps[step]
            for value in activeValues {
                let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 2.8, dy: 3.2)
                let capsule = Path(roundedRect: rect, cornerRadius: 6.5, style: .continuous)

                let isArpOriginUnfolded = hasArp && instrument.isMelodic && !arpPrimarySteps[step].contains(value)
                context.fill(capsule, with: .color(accent.opacity(isArpOriginUnfolded ? 0.42 : 0.94)))

                if rect.width > 8 && rect.height > 8 && !isArpOriginUnfolded {
                    var rim = Path()
                    rim.move(to: CGPoint(x: rect.minX + 4.5, y: rect.minY + 1.5))
                    rim.addLine(to: CGPoint(x: rect.maxX - 4.5, y: rect.minY + 1.5))
                    context.stroke(
                        rim,
                        with: .color(palette.accentForeground.opacity(palette.isDark ? 0.28 : 0.34)),
                        style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                    )
                }
            }
        }
    }
}

/// Isolated 120fps playhead overlay observing ONLY `SongPlaybackClock`.
private struct SongPlayheadCanvas: View {
    let clock: SongPlaybackClock
    let editingBarIndex: Int
    let instrument: StudioInstrument
    let activeSteps: [Set<Int>]
    let palette: EditorialPalette

    var body: some View {
        // Explicitly read @Observable properties at top of `body` so Observation tracks 120fps updates reliably
        let isPlaying = clock.isPlaying
        let playingBar = clock.currentBar
        let displayStep = clock.activeDisplayStep
        let _ = clock.stepPulseCount

        Canvas { context, size in
            guard isPlaying, size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else {
                return
            }

            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)

            if playingBar == editingBarIndex {
                let colRect = CGRect(
                    x: geo.gridRect.minX + CGFloat(displayStep) * geo.stepWidth,
                    y: geo.headerHeight,
                    width: geo.stepWidth,
                    height: geo.gridRect.height
                )

                // Soft Studio Indigo playhead beam
                context.fill(
                    Path(colRect),
                    with: .color(palette.accent.opacity(palette.isDark ? 0.17 : 0.11))
                )

                // Crisp left leading edge hairline
                var leadEdge = Path()
                leadEdge.move(to: CGPoint(x: colRect.minX + 0.75, y: 0))
                leadEdge.addLine(to: CGPoint(x: colRect.minX + 0.75, y: geo.gridRect.maxY))
                context.stroke(
                    leadEdge,
                    with: .color(palette.accent.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 1.5)
                )

                // Top playhead jewel dot in step ruler
                let dotCenter = CGPoint(x: colRect.midX, y: geo.headerHeight * 0.5)
                let dotRect = CGRect(x: dotCenter.x - 4.0, y: dotCenter.y - 4.0, width: 8.0, height: 8.0)
                context.fill(Path(ellipseIn: dotRect), with: .color(palette.accent))

                // Crisp luminous strike ring on active note cells hit by the playhead
                if activeSteps.indices.contains(displayStep) {
                    for value in activeSteps[displayStep] {
                        let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                        let rect = geo.cellRect(step: displayStep, visualRow: vRow).insetBy(dx: 1.8, dy: 2.2)
                        let halo = Path(roundedRect: rect, cornerRadius: 7.5, style: .continuous)
                        context.stroke(
                            halo,
                            with: .color(palette.accentForeground.opacity(palette.isDark ? 0.85 : 0.90)),
                            style: StrokeStyle(lineWidth: 1.5)
                        )
                    }
                }
            } else {
                // While editing another bar, show a subtle non-intrusive top progress bar across the ruler
                let fraction = CGFloat(displayStep + 1) / 16.0
                let progressRect = CGRect(
                    x: geo.gridRect.minX,
                    y: geo.headerHeight - 2.0,
                    width: geo.gridRect.width * fraction,
                    height: 2.0
                )
                context.fill(Path(progressRect), with: .color(palette.verified.opacity(0.65)))
            }
        }
    }
}


