import Foundation
import XCTest

final class DailyCardStoreTests: XCTestCase {
    private var isolatedSuiteName: String!
    private var utcCalendar: Calendar!

    override func setUp() {
        super.setUp()
        isolatedSuiteName = "com.michaelshu.haskelllearning.tests.dailycard.\(UUID().uuidString)"
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        utcCalendar = cal
    }

    override func tearDown() {
        if let suite = isolatedSuiteName {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        isolatedSuiteName = nil
        utcCalendar = nil
        super.tearDown()
    }

    private func makeDate(year: Int, month: Int, day: Int, hour: Int = 12, calendar: Calendar? = nil) -> Date {
        let cal = calendar ?? utcCalendar!
        let comps = DateComponents(year: year, month: month, day: day, hour: hour)
        return cal.date(from: comps)!
    }

    private func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            let t = x % y
            x = y
            y = t
        }
        return x
    }

    // MARK: - 1. Coprime Stride & 64-Day Bijection over 3,650 Days (10 Years)

    func testCoprimeStrideInvariants() {
        XCTAssertEqual(DailyCardStore.coprimeStride(for: 64), 23)
        XCTAssertEqual(gcd(DailyCardStore.coprimeStride(for: 64), 64), 1)
        XCTAssertEqual(DailyCardStore.coprimeStride(for: 0), 1)
        XCTAssertEqual(DailyCardStore.coprimeStride(for: 1), 1)
        XCTAssertEqual(DailyCardStore.coprimeStride(for: 2), 1)

        for count in 3...128 {
            let stride = DailyCardStore.coprimeStride(for: count)
            XCTAssertEqual(gcd(stride, count), 1, "Stride \(stride) must be coprime to \(count)")
            XCTAssertGreaterThanOrEqual(stride, 1)
            XCTAssertLessThan(stride, count)
        }
    }

    func testBundled64CardDeckTenYearNonRepetitionAndSlidingWindowBijection() {
        let store = DailyCardStore(bundle: .main, suiteName: isolatedSuiteName)
        XCTAssertEqual(store.cards.count, 64, "Expected all 64 flashcards loaded from bundle")
        XCTAssertEqual(Set(store.cards.map(\.id)).count, 64, "All 64 card IDs must be unique")

        let startDate = makeDate(year: 2025, month: 1, day: 1)
        let totalDays = 3_650 // 10 years

        var dailyCardIds: [String] = []
        dailyCardIds.reserveCapacity(totalDays)

        for offset in 0..<totalDays {
            let date = utcCalendar.date(byAdding: .day, value: offset, to: startDate)!
            let card = store.card(for: date, calendar: utcCalendar)
            dailyCardIds.append(card.id)
        }

        // 1. Strict zero consecutive repeats across 3,650 days
        for i in 1..<dailyCardIds.count {
            XCTAssertNotEqual(
                dailyCardIds[i],
                dailyCardIds[i - 1],
                "Consecutive repeat detected at day offset \(i): \(dailyCardIds[i])"
            )
        }

        // 2. Exact 64-card bijection on EVERY sliding 64-day window
        for windowStart in 0...(totalDays - 64) {
            let window = Set(dailyCardIds[windowStart..<(windowStart + 64)])
            XCTAssertEqual(
                window.count,
                64,
                "Sliding 64-day window starting at offset \(windowStart) failed bijection"
            )
        }
    }

    // MARK: - 2. Negative Day Ordinals & DST Transitions

    func testNegativeDayOrdinalsMaintainBijection() {
        let store = DailyCardStore(bundle: .main, suiteName: isolatedSuiteName)
        let anchorPast = makeDate(year: 2022, month: 6, day: 15)

        var seen: Set<String> = []
        for offset in 0..<64 {
            let date = utcCalendar.date(byAdding: .day, value: offset, to: anchorPast)!
            let ordinal = DailyCardStore.dayOrdinal(for: date, calendar: utcCalendar)
            XCTAssertLessThan(ordinal, 0, "Dates before 2025-01-01 must produce negative ordinals")
            let idx = DailyCardStore.cardIndex(forDayOrdinal: ordinal, count: 64)
            XCTAssertTrue((0..<64).contains(idx))
            seen.insert(store.cards[idx].id)
        }
        XCTAssertEqual(seen.count, 64, "Negative-ordinal 64-day window must remain a bijection")
    }

    func testDSTTransitionsKeepExactUnitDayOrdinalStep() throws {
        var nyCal = Calendar(identifier: .gregorian)
        nyCal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))

        // Spring-forward 2026-03-08 (23-hour day)
        let springBefore = makeDate(year: 2026, month: 3, day: 7, hour: 12, calendar: nyCal)
        let springDay = makeDate(year: 2026, month: 3, day: 8, hour: 12, calendar: nyCal)
        let springAfter = makeDate(year: 2026, month: 3, day: 9, hour: 12, calendar: nyCal)

        let o1 = DailyCardStore.dayOrdinal(for: springBefore, calendar: nyCal)
        let o2 = DailyCardStore.dayOrdinal(for: springDay, calendar: nyCal)
        let o3 = DailyCardStore.dayOrdinal(for: springAfter, calendar: nyCal)
        XCTAssertEqual(o2 - o1, 1)
        XCTAssertEqual(o3 - o2, 1)

        // Fall-back 2026-11-01 (25-hour day)
        let fallBefore = makeDate(year: 2026, month: 10, day: 31, hour: 12, calendar: nyCal)
        let fallDay = makeDate(year: 2026, month: 11, day: 1, hour: 12, calendar: nyCal)
        let fallAfter = makeDate(year: 2026, month: 11, day: 2, hour: 12, calendar: nyCal)

        let f1 = DailyCardStore.dayOrdinal(for: fallBefore, calendar: nyCal)
        let f2 = DailyCardStore.dayOrdinal(for: fallDay, calendar: nyCal)
        let f3 = DailyCardStore.dayOrdinal(for: fallAfter, calendar: nyCal)
        XCTAssertEqual(f2 - f1, 1)
        XCTAssertEqual(f3 - f2, 1)

        // nextMidnight produces start of the very next calendar day
        let nextMid = DailyCardStore.nextMidnight(after: fallDay, calendar: nyCal)
        XCTAssertEqual(DailyCardStore.dayStorageKey(for: nextMid, calendar: nyCal), "2026-11-02")
    }

    // MARK: - 3. Isolated UserDefaults Persistence (Flip, Advance, Next-Day Reset)

    func testFlipAdvancePersistenceAndNextDayReset() {
        let store = DailyCardStore(bundle: .main, suiteName: isolatedSuiteName)
        let day1 = makeDate(year: 2026, month: 5, day: 10)
        let day2 = makeDate(year: 2026, month: 5, day: 11)

        // Initial state
        let initial = store.currentState(for: day1, calendar: utcCalendar)
        XCTAssertFalse(initial.isFlipped)
        XCTAssertEqual(initial.totalCards, 64)
        XCTAssertEqual(store.dailyOffset(for: day1, calendar: utcCalendar), 0)

        // Toggle flip -> true, verified via a second store reading the same isolated suite
        let flipped = store.toggleFlip(for: day1, calendar: utcCalendar)
        XCTAssertTrue(flipped.isFlipped)
        XCTAssertEqual(flipped.card.id, initial.card.id)

        let freshStore = DailyCardStore(bundle: .main, suiteName: isolatedSuiteName)
        XCTAssertTrue(freshStore.currentState(for: day1, calendar: utcCalendar).isFlipped)

        // Toggle flip -> false
        let unflipped = freshStore.toggleFlip(for: day1, calendar: utcCalendar)
        XCTAssertFalse(unflipped.isFlipped)

        // Flip to true, then advance -> lands on next card with isFlipped == false
        _ = store.toggleFlip(for: day1, calendar: utcCalendar)
        let advanced = store.advanceDailyCard(for: day1, calendar: utcCalendar)
        XCTAssertFalse(advanced.isFlipped)
        XCTAssertNotEqual(advanced.card.id, initial.card.id)
        XCTAssertEqual(store.dailyOffset(for: day1, calendar: utcCalendar), 1)

        // Next calendar day automatically resets dailyOffset to 0 and isFlipped to false
        XCTAssertEqual(store.dailyOffset(for: day2, calendar: utcCalendar), 0)
        let day2State = store.currentState(for: day2, calendar: utcCalendar)
        XCTAssertFalse(day2State.isFlipped)
        XCTAssertEqual(day2State.card.id, store.card(for: day2, calendar: utcCalendar).id)

        // Advancing 63 more times on day1 wraps cleanly modulo 64 back to initial card
        var wrapped = advanced
        for _ in 0..<63 {
            wrapped = store.advanceDailyCard(for: day1, calendar: utcCalendar)
        }
        XCTAssertEqual(store.dailyOffset(for: day1, calendar: utcCalendar), 0)
        XCTAssertEqual(wrapped.card.id, initial.card.id)
    }

    // MARK: - 4. Lock-Screen Signature, Deep-Link URL & Formatting

    func testLockScreenSignaturePriorityAndDeepLinkURL() {
        let sigCard = DailyFlashcard(
            id: "t-1",
            chapterId: 5,
            stageLabel: "Stage",
            category: "Cat",
            frontTitle: "Map",
            frontPrompt: "Prompt",
            frontCode: "map :: ? -> ?",
            backAnswer: "Answer line 1\nAnswer line 2",
            backCode: "-- comment\nmap :: (a -> b) -> [a] -> [b] -- inline note\nmap _ [] = []",
            intuitionNote: ""
        )
        XCTAssertEqual(sigCard.formattedChapterNumber, "05")
        XCTAssertEqual(sigCard.chapterURL.absoluteString, "haskelllearning://chapter/5")
        XCTAssertEqual(sigCard.lockScreenSignature, "map :: (a -> b) -> [a] -> [b]")
        XCTAssertEqual(sigCard.conciseIntuitionNote, "Answer line 1 Answer line 2")

        // Falls back to frontCode signature when backCode has no `::`
        let frontSigCard = DailyFlashcard(
            id: "t-2",
            chapterId: 14,
            stageLabel: "Stage",
            category: "Cat",
            frontTitle: "Bind",
            frontPrompt: "Prompt",
            frontCode: "(>>=) :: Monad m => m a -> (a -> m b) -> m b",
            backAnswer: "Sequential bind",
            backCode: "-- pure note only",
            intuitionNote: "Chain effects"
        )
        XCTAssertEqual(frontSigCard.formattedChapterNumber, "14")
        XCTAssertEqual(frontSigCard.chapterURL.absoluteString, "haskelllearning://chapter/14")
        XCTAssertEqual(frontSigCard.lockScreenSignature, "(>>=) :: Monad m => m a -> (a -> m b) -> m b")
        XCTAssertEqual(frontSigCard.conciseIntuitionNote, "Chain effects")

        // Date stamps
        let d = makeDate(year: 2026, month: 9, day: 4)
        XCTAssertEqual(DailyCardStore.fullDateStamp(for: d, calendar: utcCalendar), "2026.09.04")
        XCTAssertEqual(DailyCardStore.shortDateStamp(for: d, calendar: utcCalendar), "09.04")
        XCTAssertEqual(DailyCardStore.dayStorageKey(for: d, calendar: utcCalendar), "2026-09-04")
    }

    func testAll64BundledCardsHaveValidURLsAndNonEmptyDisplaySnippets() {
        let store = DailyCardStore(bundle: .main, suiteName: isolatedSuiteName)
        XCTAssertEqual(store.cards.count, 64)

        for card in store.cards {
            XCTAssertTrue(
                card.chapterURL.absoluteString.hasPrefix("haskelllearning://chapter/"),
                "Invalid URL for \(card.id): \(card.chapterURL)"
            )
            XCTAssertTrue((1...20).contains(card.chapterId), "Chapter out of range for \(card.id)")
            XCTAssertFalse(card.lockScreenSignature.isEmpty, "Empty lockScreenSignature for \(card.id)")
            XCTAssertFalse(card.compactCodePreview.isEmpty, "Empty compactCodePreview for \(card.id)")
            XCTAssertFalse(card.mediumCodeSnippet.isEmpty, "Empty mediumCodeSnippet for \(card.id)")
            XCTAssertFalse(card.largeCodeBlock.isEmpty, "Empty largeCodeBlock for \(card.id)")
            XCTAssertFalse(card.conciseAnswerSummary.isEmpty, "Empty conciseAnswerSummary for \(card.id)")
        }
    }
}
