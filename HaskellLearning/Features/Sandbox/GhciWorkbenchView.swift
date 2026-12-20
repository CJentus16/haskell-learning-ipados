import Observation
import SwiftUI
import UIKit

// MARK: - GHCi Quick Preset Model

private struct GhciPreset: Identifiable {
    let id: String
    let label: String
    let command: GhciCommand
    let code: String
}

// MARK: - GHCi Workbench View

public struct GhciWorkbenchView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let isEmbedded: Bool

    @State private var isDropTargeted: Bool = false
    @State private var copiedEntryId: UUID? = nil

    private static let presets: [GhciPreset] = [
        GhciPreset(
            id: "lazy-fibs",
            label: "惰性斐波那契",
            command: .eval,
            code: "let fibs = 0 : 1 : zipWith (+) fibs (tail fibs) in take 12 fibs"
        ),
        GhciPreset(
            id: "foldr-vs-foldl",
            label: "foldr vs foldl'",
            command: .eval,
            code: "(foldr (:) [] [1..5], foldl' (+) 0 [1..100])"
        ),
        GhciPreset(
            id: "maybe-bind",
            label: "Maybe >>=",
            command: .eval,
            code: "Just 21 >>= (\\x -> Just (x * 2)) >>= (\\y -> if y > 40 then Just y else Nothing)"
        ),
        GhciPreset(
            id: "applicative",
            label: "Applicative <*>",
            command: .eval,
            code: "[(+1), (*10)] <*> [1, 2, 3]"
        ),
        GhciPreset(
            id: "type-fmap",
            label: ":t fmap",
            command: .type,
            code: "fmap"
        ),
        GhciPreset(
            id: "quicksort",
            label: "QuickSort",
            command: .eval,
            code: """
            qsort [] = []
            qsort (x:xs) = qsort [a | a <- xs, a <= x] ++ [x] ++ qsort [b | b <- xs, b > x]
            qsort [5, 1, 9, 3, 7, 2, 8, 4]
            """
        )
    ]

    public init(isEmbedded: Bool = true) {
        self.isEmbedded = isEmbedded
    }

    private var isCompactContainer: Bool {
        !isEmbedded || horizontalSizeClass != .regular
    }

    public var body: some View {
        @Bindable var bindableStore = store

        VStack(spacing: 0) {
            headerSection
            HairlineDivider()

            // Main scrollable REPL + pinned editor layout
            VStack(spacing: 0) {
                presetStripSection
                    .padding(.horizontal, isCompactContainer ? 12 : 20)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                inputEditorSection(codeBinding: $bindableStore.ghciDraftCode)
                    .padding(.horizontal, isCompactContainer ? 12 : 20)

                actionBarSection
                    .padding(.horizontal, isCompactContainer ? 12 : 20)
                    .padding(.vertical, 10)

                HairlineDivider()

                transcriptSection
            }
            .frame(maxWidth: isEmbedded ? EditorialMetrics.breakoutMaxWidth : .infinity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
    }

    // MARK: - Header & Engine Selector

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(store.isEvaluatingGhci ? palette.warn : palette.verified)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(isEmbedded ? "GHCi 交互工作台" : "GHCi 速算抽屉")
                        .font(isEmbedded ? EditorialFonts.sectionHeading : EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 6)

                if store.isEvaluatingGhci {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("求值中…")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.accent)
                    }
                } else {
                    EditorialBadge("\(store.ghciHistory.count) 条记录", tone: .neutral)
                }
            }

            // Engine preference pill selector
            HStack(spacing: 8) {
                Text("引擎")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(GhciEnginePreference.allCases) { pref in
                            let isSelected = store.ghciEnginePreference == pref
                            Button {
                                store.ghciEnginePreference = pref
                            } label: {
                                Text(engineShortLabel(pref))
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.secondaryInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? palette.accent : palette.linen)
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel("切换引擎为 \(pref.displayName)")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, isCompactContainer ? 12 : 20)
        .padding(.vertical, isEmbedded ? 14 : 11)
        .background(palette.folio)
    }

    private func engineShortLabel(_ pref: GhciEnginePreference) -> String {
        switch pref {
        case .auto: return "自动"
        case .playground: return "Playground GHC"
        case .offline: return "本地离线"
        }
    }

    // MARK: - Quick-Insert Preset Chips

    private var presetStripSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.presets) { preset in
                    Button {
                        store.ghciDraftCode = preset.code
                        store.ghciCommand = preset.command
                        Task {
                            await store.evaluateGhci(code: preset.code, command: preset.command)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkle")
                                .font(.caption2)
                                .foregroundStyle(palette.accent)
                            Text(preset.label)
                                .font(EditorialFonts.codeCaption)
                                .foregroundStyle(palette.ink)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.folio, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("载入并运行预设：\(preset.label)")
                }
            }
        }
    }

    // MARK: - Input Editor with Drop Destination

    private func inputEditorSection(codeBinding: Binding<String>) -> some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(store.ghciCommand.promptPrefix)
                        .font(EditorialFonts.codeCaption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.codeAccent)

                    Text("输入表达式、定义或拖拽代码片段至此")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeMuted)
                        .lineLimit(1)

                    Spacer()

                    if !store.ghciDraftCode.isEmpty {
                        Button {
                            store.ghciDraftCode = ""
                        } label: {
                            Image(systemName: "xmark.circle")
                                .font(.caption)
                                .foregroundStyle(palette.codeMuted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清空输入区")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.04))

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 1)

                TextEditor(text: codeBinding)
                    .font(EditorialFonts.codeBody)
                    .foregroundStyle(palette.codeInk)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: isEmbedded ? 104 : 84, maxHeight: isEmbedded ? 180 : 136)
                    .padding(10)
                    .accessibilityLabel("GHCi 代码输入区")
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? palette.codeAccent : (palette.isDark ? palette.structuralRule : Color(hex: "#1A1B1E").opacity(0.22)),
                        lineWidth: isDropTargeted ? 2.5 : 1
                    )
            )
            .shadow(color: isDropTargeted ? palette.codeAccent.opacity(0.28) : .clear, radius: 10)

            if isDropTargeted {
                Label("松开以放入 GHCi", systemImage: "arrow.down.doc.fill")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(Color(hex: "#0F1115"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.codeAccent, in: Capsule())
                    .padding(10)
                    .transition(.opacity)
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let dropped = items.first?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !dropped.isEmpty else {
                return false
            }
            store.ghciDraftCode = dropped
            return true
        } isTargeted: { targeted in
            if reduceMotion {
                isDropTargeted = targeted
            } else {
                withAnimation(.easeOut(duration: 0.14)) {
                    isDropTargeted = targeted
                }
            }
        }
    }

    // MARK: - Action Bar

    private var actionBarSection: some View {
        GhciWrapLayout(spacing: 8) {
            Button {
                execute(command: .eval)
            } label: {
                Label("运行", systemImage: "play.fill")
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            .disabled(store.isEvaluatingGhci || store.ghciDraftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.return, modifiers: .command)
            .accessibilityLabel("运行表达式，快捷键 Command Return")

            Button {
                execute(command: .type)
            } label: {
                Text(":t 类型")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(store.isEvaluatingGhci || store.ghciDraftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("查询表达式类型")

            Button {
                execute(command: .kind)
            } label: {
                Text(":k Kind")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(store.isEvaluatingGhci || store.ghciDraftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("查询类型构造子 Kind")

            Button {
                execute(command: .info)
            } label: {
                Text(":info")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(store.isEvaluatingGhci || store.ghciDraftCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("查询符号详细信息")

            Button {
                store.resetGhciSession()
            } label: {
                Label("重置会话", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(EditorialGhostButtonStyle(tint: palette.warn))
            .accessibilityLabel("重置 GHCi 会话绑定")

            Button {
                store.clearGhciHistory()
            } label: {
                Label("清空记录", systemImage: "trash")
            }
            .buttonStyle(EditorialGhostButtonStyle(tint: palette.secondaryInk))
            .disabled(store.ghciHistory.isEmpty)
            .keyboardShortcut("k", modifiers: .command)
            .accessibilityLabel("清空 REPL 历史记录，快捷键 Command K")
        }
    }

    // MARK: - Scrollable REPL Transcript

    private var transcriptSection: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if store.ghciHistory.isEmpty {
                    emptyTranscriptPlaceholder
                        .padding(.horizontal, isCompactContainer ? 14 : 24)
                        .padding(.vertical, 36)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(store.ghciHistory) { entry in
                            transcriptCard(entry)
                                .id(entry.id)
                        }
                    }
                    .padding(.horizontal, isCompactContainer ? 12 : 20)
                    .padding(.vertical, 14)
                }
            }
            .onChange(of: store.ghciHistory.count) { _, _ in
                guard let lastId = store.ghciHistory.last?.id else { return }
                if reduceMotion {
                    proxy.scrollTo(lastId, anchor: .bottom)
                } else {
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var emptyTranscriptPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.title)
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)

            Text("GHCi 交互会话已就绪")
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)

            Text("支持在线 Haskell Playground (GHC 9.10) 与内置 JavaScriptCore 离线惰性求值双引擎自动切换。轻点上方预设芯片、拖拽任意代码板至此，或按 ⌘↩ 立即求值。")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .frame(maxWidth: 460)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func transcriptCard(_ entry: GhciHistoryEntry) -> some View {
        let isCopied = copiedEntryId == entry.id

        return VStack(alignment: .leading, spacing: 10) {
            // Input expression row
            HStack(alignment: .top, spacing: 8) {
                Text(entry.command.promptPrefix)
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                    .padding(.top, 2)

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(entry.input)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    Button {
                        copyEntry(entry)
                    } label: {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(isCopied ? palette.verified : palette.secondaryInk)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("复制此条求值结果")

                    Button {
                        store.ghciDraftCode = entry.input
                        store.ghciCommand = entry.command
                        Task {
                            await store.evaluateGhci(code: entry.input, command: entry.command)
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重新运行此表达式")
                }
            }

            // Metadata badges
            GhciWrapLayout(spacing: 6) {
                EditorialBadge(
                    entry.result.engine.displayLabel,
                    tone: entry.result.engine == .haskellPlayground ? .accent : .neutral
                )

                EditorialBadge("\(entry.result.elapsedMs) ms", tone: .neutral)

                if let version = entry.result.ghcVersion, !version.isEmpty {
                    EditorialBadge(version, tone: .neutral)
                }

                if !entry.result.ok {
                    EditorialBadge("Error", tone: .fault, systemImage: "exclamationmark.triangle")
                }
            }

            // Optional fallback notice
            if let notice = entry.result.fallbackNotice, !notice.isEmpty {
                Label(notice, systemImage: "arrow.triangle.branch")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.warn)
            }

            // Optional inferred type badge
            if let inferred = entry.result.inferredType, !inferred.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(inferred)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.accent)
                        .textSelection(.enabled)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            // Stdout
            if !entry.result.stdout.isEmpty {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(entry.result.stdout)
                        .font(EditorialFonts.codeBody)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // Stderr
            if !entry.result.stderr.isEmpty {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(entry.result.stderr)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.fault)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.faultTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.fault.opacity(0.32), lineWidth: 1)
                )
            }
        }
        .padding(14)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    entry.result.ok ? palette.hairline : palette.fault.opacity(0.38),
                    lineWidth: palette.isHighContrast ? 1.5 : 1
                )
        )
        .draggable(entry.input)
        .contextMenu {
            Button("复制输入表达式", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = entry.input
            }
            if !entry.result.stdout.isEmpty {
                Button("复制输出结果", systemImage: "text.quote") {
                    UIPasteboard.general.string = entry.result.stdout
                }
            }
            Button("载入到编辑区", systemImage: "square.and.pencil") {
                store.ghciDraftCode = entry.input
                store.ghciCommand = entry.command
            }
            Button("重新运行", systemImage: "arrow.clockwise") {
                Task {
                    await store.evaluateGhci(code: entry.input, command: entry.command)
                }
            }
            Button("查询 :t 类型", systemImage: "function") {
                Task {
                    await store.evaluateGhci(code: entry.input, command: .type)
                }
            }
        }
    }

    // MARK: - Actions

    private func execute(command: GhciCommand) {
        store.ghciCommand = command
        Task {
            await store.evaluateGhci(code: store.ghciDraftCode, command: command)
        }
    }

    private func copyEntry(_ entry: GhciHistoryEntry) {
        let output = entry.result.stdout.isEmpty ? entry.result.stderr : entry.result.stdout
        UIPasteboard.general.string = output.isEmpty ? entry.input : output
        copiedEntryId = entry.id
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if copiedEntryId == entry.id {
                    copiedEntryId = nil
                }
            }
        }
    }
}

// MARK: - Wrapping Action Bar Layout

private struct GhciWrapLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                maxRowWidth = max(maxRowWidth, x - spacing)
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        maxRowWidth = max(maxRowWidth, max(0, x - spacing))
        let resolvedWidth = proposal.width ?? maxRowWidth
        return CGSize(width: resolvedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
