import SwiftUI
import UIKit

// MARK: - 4. Isolated Interactive Takeaways Checklist

struct MonographTakeawaysView: View {
    let takeaways: PreparedTakeaways
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(takeaways: PreparedTakeaways, fontScale: ReaderFontScale, palette: EditorialPalette) {
        self.takeaways = takeaways
        self.fontScale = fontScale
        self.palette = palette
    }

    private func takeawayKey(for item: PreparedTakeawayItem) -> String {
        "\(takeaways.chapterId):\(item.index)"
    }

    var body: some View {
        let checkedCount = takeaways.items.reduce(0) { partial, item in
            partial + (store.isTakeawayChecked(takeawayKey(for: item)) ? 1 : 0)
        }

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("悟")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("核心收获自检")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Text("\(checkedCount) / \(takeaways.items.count)")
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(checkedCount == takeaways.items.count ? palette.jade : palette.mutedInk)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: checkedCount
                        )
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(takeaways.items) { item in
                    let key = takeawayKey(for: item)
                    let isChecked = store.isTakeawayChecked(key)

                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            store.toggleTakeaway(key)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.jade : palette.mutedInk)
                                .padding(.top, 3)
                                .accessibilityHidden(true)

                            if !isChecked {
                                MonographProseSurfaceRepresentable(surface: item.surface)
                                    .equatable()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(item.text)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .strikethrough(true, color: palette.mutedInk)
                                    .lineSpacing(fontScale.lineSpacing - 1.5)
                            }

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.84))
                    .accessibilityLabel("收获项 \(item.index + 1)：\(item.rawText)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])

                    HairlineDivider()
                }
            }
        }
    }
}

// MARK: - 5. Brilliant.org Interwoven Active Checkpoints (Play First, Fail Safely, Then Explain)

/// Zero-`@Environment`, zero-`.animation` segmented progress track for scrolling Reader quiz rows.
struct ReaderSegmentedProgressStrip: View {
    let total: Int
    let completedIndices: Set<Int>
    let activeIndex: Int?
    let palette: EditorialPalette

    var body: some View {
        if total > 0 {
            HStack(spacing: total > 10 ? 3 : 4) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index
                    let fill: Color = isCompleted
                        ? palette.jade
                        : (isActive ? palette.accent.opacity(0.65) : palette.hairline)
                    Capsule(style: .continuous)
                        .fill(fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: isActive ? 6 : 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
        }
    }
}

struct MonographQuizzesHeaderView: View {
    let header: PreparedQuizHeader
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store

    init(header: PreparedQuizHeader, palette: EditorialPalette, fontScale: ReaderFontScale) {
        self.header = header
        self.palette = palette
        self.fontScale = fontScale
    }

    private var solvedIndices: Set<Int> {
        var result: Set<Int> = []
        for (idx, quizId) in header.chapterQuizIds.enumerated() {
            let expected = header.quizAnswerMap[quizId]
            if store.isCheckpointSolved(quizId) || (expected != nil && store.quizAnswers[quizId] == expected) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let total = max(header.chapterQuizIds.count, header.quizAnswerMap.count)
        let solved = solvedIndices

        VStack(alignment: .leading, spacing: 12) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("测")
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(header.hasInlinePreCheckpoint ? "终章精通检验" : "随堂概念检验")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("已掌握 \(solved.count) / \(total)")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(solved.count == total ? palette.jade : palette.accent)
            }

            ReaderSegmentedProgressStrip(
                total: total,
                completedIndices: solved,
                activeIndex: nil,
                palette: palette
            )
        }
    }
}

struct MonographQuizHeaderLeaf: View {
    let quiz: PreparedQuiz
    let solved: Bool
    let lastAttemptWasWrong: Bool
    let solvedIndices: Set<Int>
    let totalCheckpoints: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        let leadFg: Color = solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.ink)
        let leadBg: Color = solved ? palette.jadeTint : (quiz.isInlinePulse ? palette.accentTint : palette.linen)
        let leadBorder: Color = (quiz.isInlinePulse || solved) ? Color.clear : palette.hairline

        let showStatusPill = solved || lastAttemptWasWrong
        let statusIcon: String = solved ? "checkmark.seal.fill" : "lightbulb.fill"
        let statusLabel: String = solved ? "已掌握" : "再试一次"
        let statusFg: Color = solved ? palette.jade : palette.vermilion
        let statusBg: Color = solved ? palette.jadeTint : palette.vermilionTint

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    if quiz.isInlinePulse {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(quiz.isInlinePulse ? "主动检查点" : "检查点")
                        .font(
                            EditorialFonts.scaled(
                                11.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                }
                .foregroundStyle(leadFg)
                .padding(.horizontal, quiz.isInlinePulse ? 9 : 8)
                .padding(.vertical, quiz.isInlinePulse ? 4 : 3.5)
                .background(Capsule().fill(leadBg))
                .overlay(Capsule().strokeBorder(leadBorder, lineWidth: 0.5))

                Text("\(quiz.quizIndex + 1) / \(totalCheckpoints)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 8)

                if showStatusPill {
                    HStack(spacing: 4) {
                        Image(systemName: statusIcon)
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text(statusLabel)
                            .font(
                                lastAttemptWasWrong && !solved
                                    ? EditorialFonts.scaled(11, weight: .semibold, scale: fontScale)
                                    : EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale)
                            )
                    }
                    .foregroundStyle(statusFg)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(statusBg))
                }
            }

            ReaderSegmentedProgressStrip(
                total: totalCheckpoints,
                completedIndices: solvedIndices,
                activeIndex: quiz.quizIndex,
                palette: palette
            )
        }
    }
}

struct MonographQuizOptionRow: View {
    let option: PreparedQuizOption
    let solved: Bool
    let isOptionCorrect: Bool
    let wasTriedWrong: Bool
    let shakeTrigger: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let onTap: () -> Void

    var body: some View {
        let showAsMasteredCorrect = solved && isOptionCorrect
        let isDimmedAfterSolve = solved && !isOptionCorrect
        let strokeColor: Color = showAsMasteredCorrect
            ? palette.jade.opacity(0.75)
            : (wasTriedWrong ? palette.vermilion.opacity(0.55) : palette.hairline)
        let fillColor: Color = showAsMasteredCorrect
            ? palette.jadeTint
            : (wasTriedWrong ? palette.vermilionTint : palette.canvas)
        let badgeBg: Color = showAsMasteredCorrect
            ? palette.jade
            : (wasTriedWrong ? palette.vermilion : palette.linen)
        let badgeFg: Color = (showAsMasteredCorrect || wasTriedWrong)
            ? palette.accentForeground
            : palette.secondaryInk

        let rowShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let badgeShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                Text(option.letter)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(badgeFg)
                    .frame(width: 26, height: 26)
                    .background(badgeBg, in: badgeShape)
                    .accessibilityHidden(true)

                if !solved && !wasTriedWrong {
                    MonographProseSurfaceRepresentable(surface: option.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(option.text)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(
                            isDimmedAfterSolve
                                ? palette.mutedInk
                                : (wasTriedWrong ? palette.secondaryInk : palette.ink)
                        )
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                }

                Spacer(minLength: 8)

                if showAsMasteredCorrect {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                } else if wasTriedWrong {
                    Text("再想想")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.vermilion)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(fillColor, in: rowShape)
            .overlay(
                rowShape.strokeBorder(
                    strokeColor,
                    lineWidth: (showAsMasteredCorrect || wasTriedWrong) ? 1.25 : 0.6
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.86))
        .disabled(solved)
        .accessibilityLabel(
            "选项 \(option.letter)：\(option.rawText)" +
            (showAsMasteredCorrect ? "，正确答案" : (wasTriedWrong ? "，已尝试，可查看引导再选" : ""))
        )
        .accessibilityAddTraits(showAsMasteredCorrect ? .isSelected : [])
    }
}

struct MonographQuizHintLeaf: View {
    let hint: AttributedString
    let lastAttemptWasWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("思路提示")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
            }

            Text(hint)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(5.5 * fontScale.scaleMultiplier)
        }
        .padding(.leading, 13.5)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .padding(.top, 14)
        .transition(.opacity)
    }
}

struct MonographQuizDebriefLeaf: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption)
                        .accessibilityHidden(true)
                    Text("已掌握")
                        .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.jade)

                Text(quiz.explanation)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
            }
            .padding(.leading, 14.5)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(palette.jade)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.jadeTint)
            )

            if let nextAnchor = quiz.nextScrollAnchorId {
                HStack {
                    Spacer()
                    Button {
                        StudioHaptics.tap()
                        actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                    } label: {
                        HStack(spacing: 6) {
                            Text(quiz.nextScrollLabel ?? "继续下一节")
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                }
            }
        }
        .padding(.top, 14)
        .transition(.opacity)
    }
}

struct MonographQuizBlockView: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var wrongAttemptOptionIds: Set<Int> = []
    @State private var wrongShakeTriggers: [Int: Int] = [:]
    @State private var lastAttemptWasWrong: Bool = false
    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false

    init(
        quiz: PreparedQuiz,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        palette: EditorialPalette,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.quiz = quiz
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
        self.actionRouter = actionRouter
    }

    private var isSolved: Bool {
        store.isCheckpointSolved(quiz.quizId) || store.quizAnswers[quiz.quizId] == quiz.correctIndex
    }

    private var solvedIndicesInChapter: Set<Int> {
        var result: Set<Int> = []
        for (idx, qid) in quiz.chapterQuizIds.enumerated() {
            if store.isCheckpointSolved(qid) || (qid == quiz.quizId && isSolved) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let solved = isSolved
        let solvedIndices = solvedIndicesInChapter
        let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.structuralRule))
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                MonographQuizHeaderLeaf(
                    quiz: quiz,
                    solved: solved,
                    lastAttemptWasWrong: lastAttemptWasWrong,
                    solvedIndices: solvedIndices,
                    totalCheckpoints: totalCheckpoints,
                    fontScale: fontScale,
                    palette: palette,
                    legibilityWeight: legibilityWeight
                )

                MonographProseSurfaceRepresentable(surface: quiz.questionSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(quiz.options) { option in
                        MonographQuizOptionRow(
                            option: option,
                            solved: solved,
                            isOptionCorrect: option.id == quiz.correctIndex,
                            wasTriedWrong: !solved && wrongAttemptOptionIds.contains(option.id),
                            shakeTrigger: wrongShakeTriggers[option.id] ?? 0,
                            fontScale: fontScale,
                            palette: palette,
                            onTap: { handleOptionTap(option) }
                        )
                    }
                }

                // Flat single-pass HStack (<=3 chips) with zero-@Environment, zero-.hoverEffect leaves
                HStack(spacing: 8) {
                    if !solved {
                        ReaderLightweightDisclosureChip(
                            title: "思路引导",
                            expandedTitle: "收起引导",
                            systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                            isExpanded: $showHint,
                            palette: palette,
                            fontScale: fontScale,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if quiz.codeCheckSurface != nil {
                        ReaderLightweightDisclosureChip(
                            title: "心算表达式",
                            expandedTitle: "收起推演式",
                            systemImage: "function",
                            isExpanded: $showCodeCheck,
                            tint: palette.accent,
                            palette: palette,
                            fontScale: fontScale,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if solved || !wrongAttemptOptionIds.isEmpty {
                        ReaderLightweightResetButton(
                            title: "重新作答",
                            palette: palette,
                            fontScale: fontScale
                        ) {
                            ReaderInteractiveTapGate.markHandled()
                            toggleAnimated {
                                wrongAttemptOptionIds.removeAll()
                                lastAttemptWasWrong = false
                                showHint = false
                                store.quizAnswers.removeValue(forKey: quiz.quizId)
                                store.solvedCheckpointIds.remove(quiz.quizId)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if showHint && !solved {
                    MonographQuizHintLeaf(
                        hint: quiz.hint,
                        lastAttemptWasWrong: lastAttemptWasWrong,
                        fontScale: fontScale,
                        palette: palette
                    )
                }

                if showCodeCheck, let codeCheckSurface = quiz.codeCheckSurface {
                    MonographCodeSurfaceRepresentable(surface: codeCheckSurface)
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .transition(.opacity)
                }

                if solved {
                    MonographQuizDebriefLeaf(
                        quiz: quiz,
                        fontScale: fontScale,
                        palette: palette,
                        actionRouter: actionRouter
                    )
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                solved ? palette.jade.opacity(palette.isHighContrast ? 0.55 : 0.28) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
    }

    private func handleOptionTap(_ option: PreparedQuizOption) {
        ReaderInteractiveTapGate.markHandled()
        guard !isSolved else { return }
        if option.id == quiz.correctIndex {
            StudioHaptics.success()
            toggleAnimated {
                lastAttemptWasWrong = false
                showHint = false
                store.recordQuizAnswer(option.id, for: quiz.quizId, isCorrect: nil)
                store.markCheckpointSolved(quiz.quizId)
            }
        } else {
            StudioHaptics.softError()
            wrongAttemptOptionIds.insert(option.id)
            wrongShakeTriggers[option.id, default: 0] += 1
            toggleAnimated {
                lastAttemptWasWrong = true
                showHint = true
            }
        }
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}

// MARK: - 6. Isolated Exercise Block (Interactive Blank-Fill Practice for All 58 Exercises, Zero Copy Buttons)

struct MonographExercisePracticeLeaf: View {
    let exercise: PreparedExercise
    let isCompleted: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onVerified: () -> Void

    @State private var filledChoiceIds: [String?]
    @State private var verificationState: VerificationState = .editing

    private enum VerificationState: Equatable {
        case editing
        case verified
        case mismatch
    }

    init(
        exercise: PreparedExercise,
        isCompleted: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        reduceMotion: Bool,
        onVerified: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.isCompleted = isCompleted
        self.fontScale = fontScale
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.onVerified = onVerified
        self._filledChoiceIds = State(initialValue: Array(repeating: nil, count: exercise.practice.expectedTokens.count))
    }

    private var activeBlankIndex: Int? {
        filledChoiceIds.firstIndex(where: { $0 == nil })
    }

    private var usedChoiceIds: Set<String> {
        Set(filledChoiceIds.compactMap { $0 })
    }

    private func choiceText(for choiceId: String?) -> String? {
        guard let choiceId else { return nil }
        return exercise.practice.choices.first(where: { $0.id == choiceId })?.text
    }

    private func slotIsCorrect(_ index: Int) -> Bool {
        guard index < exercise.practice.expectedTokens.count,
              let text = choiceText(for: filledChoiceIds[index]) else {
            return false
        }
        return text == exercise.practice.expectedTokens[index]
    }

    var body: some View {
        let practice = exercise.practice
        let isVerified = verificationState == .verified || (isCompleted && verificationState == .editing && filledChoiceIds.allSatisfy { $0 == nil })
        let wellShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let borderTint: Color = {
            switch verificationState {
            case .verified:
                return palette.jade.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .mismatch:
                return palette.vermilion.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .editing:
                return isCompleted ? palette.jade.opacity(0.28) : palette.hairline
            }
        }()

        VStack(alignment: .leading, spacing: 12) {
            // Interactive blank-fill code/expression template
            VStack(alignment: .leading, spacing: 8) {
                ForEach(practice.lines) { line in
                    EditorialFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                        ForEach(line.segments) { segment in
                            if let blankIdx = segment.blankIndex {
                                blankSlotButton(index: blankIdx)
                            } else {
                                Text(HaskellSyntaxHighlighter.highlight(segment.text))
                                    .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, 4)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell, in: wellShape)
            .overlay(wellShape.strokeBorder(borderTint, lineWidth: verificationState == .editing ? 0.6 : 1.1))

            // Candidate token pills tray
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(practice.choices) { choice in
                    let isUsed = usedChoiceIds.contains(choice.id)
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        handleChoiceTap(choice)
                    } label: {
                        Text(choice.text)
                            .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                            .strikethrough(isUsed, color: palette.tintedSelectionInk.opacity(0.58))
                            .foregroundStyle(isUsed ? palette.tintedSelectionInk.opacity(0.58) : palette.ink)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .frame(minHeight: 34)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(isUsed ? palette.tintedSelectionFill.opacity(0.55) : palette.canvas)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isUsed ? palette.hairline : palette.structuralRule.opacity(0.55),
                                        lineWidth: isUsed ? 0.5 : 0.6
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
                    .disabled(isUsed || verificationState == .verified)
                    .accessibilityLabel("候选符号 \(choice.text)\(isUsed ? "，已填入" : "")")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Instant feedback footer (quiet editorial tone, zero XP/gamification)
            HStack(spacing: 10) {
                if verificationState == .verified {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("验证通过")
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else if verificationState == .mismatch {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("红色空位有偏差，轻点空位可重填")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)
                } else if isVerified {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("已完成验证，可重新练习")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else {
                    Text("按顺序轻点下方符号填入空位（\(filledChoiceIds.compactMap { $0 }.count) / \(practice.expectedTokens.count)）")
                        .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 4)

                if filledChoiceIds.contains(where: { $0 != nil }) {
                    ReaderLightweightResetButton(
                        title: "重置",
                        palette: palette,
                        fontScale: fontScale
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        resetPractice()
                    }
                }
            }
        }
        .padding(.leading, 36)
        .padding(.top, 14)
        .transition(.opacity)
    }

    @ViewBuilder
    private func blankSlotButton(index: Int) -> some View {
        let filledText = choiceText(for: filledChoiceIds[index])
        let isNextActive = (activeBlankIndex == index && verificationState == .editing)
        let isCorrectSlot = (verificationState == .verified) || (verificationState == .mismatch && slotIsCorrect(index))
        let isWrongSlot = (verificationState == .mismatch && !slotIsCorrect(index))

        let bgColor: Color = {
            if isCorrectSlot { return palette.jadeTint }
            if isWrongSlot { return palette.vermilionTint }
            if filledText != nil { return palette.accentTint }
            return isNextActive ? palette.accentTint.opacity(0.65) : palette.canvas
        }()

        let fgColor: Color = {
            if isCorrectSlot { return palette.jade }
            if isWrongSlot { return palette.vermilion }
            if filledText != nil { return palette.accent }
            return isNextActive ? palette.accent : palette.mutedInk
        }()

        let borderColor: Color = {
            if isCorrectSlot { return palette.jade.opacity(0.65) }
            if isWrongSlot { return palette.vermilion.opacity(0.75) }
            if isNextActive { return palette.accent }
            return filledText != nil ? palette.accent.opacity(0.45) : palette.structuralRule.opacity(0.45)
        }()

        let slotShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button {
            ReaderInteractiveTapGate.markHandled()
            guard filledChoiceIds[index] != nil else { return }
            StudioHaptics.tap()
            filledChoiceIds[index] = nil
            verificationState = .editing
        } label: {
            Text(filledText ?? " \(index + 1) ")
                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(fgColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .frame(minWidth: 38, minHeight: 28)
                .background(bgColor, in: slotShape)
                .overlay(
                    slotShape.strokeBorder(
                        borderColor,
                        lineWidth: (isNextActive || isWrongSlot || isCorrectSlot) ? 1.1 : 0.7
                    )
                )
                .contentShape(slotShape)
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
        .disabled(filledText == nil)
        .accessibilityLabel("空位 \(index + 1)：\(filledText ?? "待填")")
        .accessibilityHint(filledText != nil ? "轻点清除当前空位" : "")
    }

    private func handleChoiceTap(_ choice: PreparedExerciseTokenChoice) {
        guard verificationState != .verified,
              let nextIdx = activeBlankIndex else { return }
        StudioHaptics.selection()
        filledChoiceIds[nextIdx] = choice.id

        // Auto-verify once all blank slots are filled
        if !filledChoiceIds.contains(where: { $0 == nil }) {
            let allCorrect = exercise.practice.expectedTokens.indices.allSatisfy { slotIsCorrect($0) }
            if allCorrect {
                verificationState = .verified
                StudioHaptics.success()
                onVerified()
            } else {
                verificationState = .mismatch
                StudioHaptics.softError()
            }
        }
    }

    private func resetPractice() {
        filledChoiceIds = Array(repeating: nil, count: exercise.practice.expectedTokens.count)
        verificationState = .editing
    }
}

struct MonographExerciseDisclosuresLeaf: View {
    let exercise: PreparedExercise
    let showHint: Bool
    let showSolution: Bool
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showHint {
                Text(exercise.hint)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.accent.opacity(0.75))
                            .frame(width: 2)
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }

            if showSolution {
                MonographCodePlateLeaf(plate: exercise.solutionPlate, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }
        }
    }
}

struct MonographExerciseBlockView: View {
    let exercise: PreparedExercise
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPractice: Bool = false
    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    init(exercise: PreparedExercise, fontScale: ReaderFontScale, isWideDetail: Bool, palette: EditorialPalette) {
        self.exercise = exercise
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    var body: some View {
        let isCompleted = store.isExerciseCompleted(exercise.exerciseId)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) {
                    Text(exercise.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isCompleted ? palette.verified : palette.accent)
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.verified)
                            .accessibilityLabel("已验证完成")
                    }
                }
                .frame(width: 26, alignment: .leading)
                .padding(.top, 4)

                MonographProseSurfaceRepresentable(surface: exercise.promptSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                ReaderLightweightDisclosureChip(
                    title: "交互填空验证",
                    expandedTitle: "收起填空",
                    systemImage: isCompleted ? "checkmark.circle.fill" : "pencil.and.outline",
                    isExpanded: $showPractice,
                    tint: isCompleted ? palette.verified : palette.accent,
                    palette: palette,
                    fontScale: fontScale,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                ReaderLightweightDisclosureChip(
                    title: "思路提示",
                    expandedTitle: "隐藏思路",
                    systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                    isExpanded: $showHint,
                    palette: palette,
                    fontScale: fontScale,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                ReaderLightweightDisclosureChip(
                    title: "参考解答",
                    expandedTitle: "收起解答",
                    systemImage: showSolution ? "doc.text.fill" : "doc.text.magnifyingglass",
                    isExpanded: $showSolution,
                    palette: palette,
                    fontScale: fontScale,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 36)

            if showPractice {
                MonographExercisePracticeLeaf(
                    exercise: exercise,
                    isCompleted: isCompleted,
                    fontScale: fontScale,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    onVerified: {
                        store.markExerciseCompleted(exercise.exerciseId)
                    }
                )
            }

            if showHint || showSolution {
                MonographExerciseDisclosuresLeaf(
                    exercise: exercise,
                    showHint: showHint,
                    showSolution: showSolution,
                    fontScale: fontScale,
                    isWideDetail: isWideDetail,
                    palette: palette
                )
            }
        }
        .padding(20)
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                isCompleted ? palette.verified.opacity(palette.isHighContrast ? 0.50 : 0.25) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.5
            )
        )
    }
}

// MARK: - 7. Isolated Marginalia Notes & Pencil Scratchpad (Zero Parent Body Invalidation on Disk Stat)

struct MonographNotesSectionView: View {
    let chapterId: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    @Environment(AppStateStore.self) private var store

    @State private var hasSavedScratchpad: Bool = false
    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var isEditingNote: Bool = false
    @FocusState private var isEditorFocused: Bool

    init(
        chapterId: Int,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        actionRouter: ReaderBlockActionRouter,
        scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    ) {
        self.chapterId = chapterId
        self.fontScale = fontScale
        self.palette = palette
        self.actionRouter = actionRouter
        self.scratchpadRefreshSignal = scratchpadRefreshSignal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            notesHeader
            noteEditorSurface
            if !draftNote.isEmpty {
                HStack {
                    Spacer(minLength: 4)
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .task(id: chapterId) {
            await refreshScratchpadStatus(for: chapterId)
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                let targetId = chapterId
                Task { @MainActor in
                    await refreshScratchpadStatus(for: targetId)
                }
            }
        }
        .onChange(of: scratchpadRefreshSignal.refreshNonce) { _, _ in
            let targetId = chapterId
            Task { @MainActor in
                await refreshScratchpadStatus(for: targetId)
            }
        }
        .onAppear {
            draftNote = store.chapterNotes[chapterId] ?? ""
        }
        .onChange(of: isEditorFocused) { _, focused in
            if !focused && isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
        .onChange(of: chapterId) { oldChapterId, newChapterId in
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: oldChapterId)
            draftNote = store.chapterNotes[newChapterId] ?? ""
            isEditingNote = false
            isEditorFocused = false
        }
        .onChange(of: draftNote) { _, newValue in
            scheduleDebouncedNoteSync(newValue)
        }
        .onDisappear {
            syncTask?.cancel()
            if isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
    }

    private var notesHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("注")
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text("批注与草稿纸")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Button {
                    actionRouter.openScratchpad(chapterId: chapterId)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "scribble.variable")
                            .font(.caption)
                            .accessibilityHidden(true)
                        Text(hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸")
                    }
                    .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .frame(minHeight: 38)
                    .background(Capsule().fill(palette.accent.opacity(0.11)))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                palette.isHighContrast ? palette.accent : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.25 : 0.5
                            )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
                .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
            }
        }
    }

    // Defer UIKit `TextEditor` (`UITextView`) instantiation until the user taps to edit,
    // preventing an 8-20ms synchronous UIKit view allocation hitch during fast downward scroll.
    private var noteEditorSurface: some View {
        Group {
            if isEditingNote {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draftNote)
                        .font(EditorialFonts.readerBody(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .focused($isEditorFocused)
                        .frame(minHeight: 144)
                        .padding(14)
                        .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                    if draftNote.isEmpty {
                        Text("记录本章笔记…")
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .padding(.horizontal, 19)
                            .padding(.vertical, 22)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            } else {
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    isEditingNote = true
                    isEditorFocused = true
                } label: {
                    Group {
                        if draftNote.isEmpty {
                            Text("记录本章笔记…")
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.mutedInk)
                        } else {
                            Text(draftNote)
                                .font(EditorialFonts.readerBody(scale: fontScale))
                                .foregroundStyle(palette.ink)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 144, alignment: .topLeading)
                    .padding(.horizontal, 19)
                    .padding(.vertical, 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.90))
                .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")
                .accessibilityHint("轻点开始编辑学习笔记或使用 Apple Pencil 随手写")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    isEditingNote ? palette.accent.opacity(0.45) : palette.hairline,
                    lineWidth: isEditingNote ? 0.9 : 0.5
                )
        )
    }

    private func scheduleDebouncedNoteSync(_ newValue: String) {
        guard isEditingNote else { return }
        syncTask?.cancel()
        let targetChapter = chapterId
        syncTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                store.saveChapterNote(newValue, for: targetChapter)
            }
        }
    }

    private func refreshScratchpadStatus(for targetId: Int) async {
        let exists = await Task.detached(priority: .utility) {
            ScratchpadStorage.hasSavedDrawing(for: targetId)
        }.value
        guard !Task.isCancelled, chapterId == targetId else { return }
        if hasSavedScratchpad != exists {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasSavedScratchpad = exists
            }
        }
    }
}

// MARK: - 8. Expressive Architectural Spread Footer

struct MonographFooterPreviewLeaf: View {
    let preview: PreparedNextPreview
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("下一章预告")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                if let nextNum = preview.nextNumber {
                    Text("第 \(nextNum) 章")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }

            if let nextTitle = preview.nextTitle {
                Text(nextTitle)
                    .font(EditorialFonts.scaledSubhead(fontScale))
                    .foregroundStyle(palette.ink)
            }

            MonographProseSurfaceRepresentable(surface: preview.previewSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(width: 2)
                .accessibilityHidden(true)
        }
    }
}

struct MonographFooterSpreadCell: View {
    let target: PreparedChapterNavTarget?
    let isNext: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    /// Trait-adaptive archival numeral tone routed through `EditorialRasterColors` (zero hardcoded hex literals).
    private static let footerNumeralInk = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .mutedInk
            .withAlphaComponent(isDark ? 0.52 : 0.36)
    })

    var body: some View {
        if let target {
            Button {
                StudioHaptics.impact()
                actionRouter.navigateChapter(target.id)
            } label: {
                HStack(alignment: .center, spacing: 16) {
                    if !isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: isNext ? .trailing : .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            if !isNext {
                                Image(systemName: "arrow.left")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                            Text(isNext ? "下一章" : "上一章")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                            if isNext {
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(target.title)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(isNext ? .trailing : .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: isNext ? .trailing : .leading)

                    if isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.86))
            .accessibilityLabel("\(isNext ? "下一章" : "上一章")：第 \(target.id) 章 \(target.rawTitle)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }
}

struct MonographChapterFooterView: View {
    let footer: PreparedChapterFooter
    let isWideDetail: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        footer: PreparedChapterFooter,
        isWideDetail: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.footer = footer
        self.isWideDetail = isWideDetail
        self.palette = palette
        self.fontScale = fontScale
        self.actionRouter = actionRouter
    }

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(footer.chapterId)

        VStack(alignment: .leading, spacing: 26) {
            HairlineDivider(structural: true)

            if let preview = footer.preview {
                MonographFooterPreviewLeaf(preview: preview, fontScale: fontScale, palette: palette)
            }

            HStack {
                Spacer()
                let btnTint = isCompleted ? palette.verified : palette.accent
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    let willBeCompleted = !isCompleted
                    if willBeCompleted {
                        StudioHaptics.success()
                    } else {
                        StudioHaptics.tap()
                    }
                    EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                        store.toggleChapterCompleted(footer.chapterId, chapterTitle: footer.chapterTitle)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isCompleted)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isCompleted ? "已精读" : "标记本章已精读")
                    }
                    .font(EditorialFonts.scaled(15, weight: .medium, scale: fontScale))
                    .foregroundStyle(btnTint)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .background(Capsule().fill(btnTint.opacity(0.11)))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                palette.isHighContrast ? btnTint : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.25 : 0.5
                            )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
                .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
                Spacer()
            }

            VStack(spacing: 0) {
                HairlineDivider()

                if isWideDetail {
                    HStack(spacing: 0) {
                        MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .padding(.vertical, 12)
                            .accessibilityHidden(true)

                        MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                    }
                } else {
                    VStack(spacing: 0) {
                        if footer.previous != nil {
                            MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                            HairlineDivider()
                        }
                        if footer.next != nil {
                            MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                        }
                    }
                }

                HairlineDivider(structural: true)
            }
        }
    }
}

