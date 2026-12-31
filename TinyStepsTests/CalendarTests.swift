import Foundation
import UserNotifications
import XCTest
@testable import TinySteps

final class CalendarTests: XCTestCase {
    func testZoneChangePreservesTheLocalDayOfEveryTapAcrossNewYear() throws {
        let east = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let west = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let utc = Day.calendar(try XCTUnwrap(TimeZone(secondsFromGMT: 0)))
        let instant = try Sample.date(31, month: 12, hour: 16, in: utc)
        XCTAssertEqual(Day.key(instant, zone: east), "2027-01-01")
        XCTAssertEqual(Day.key(instant, zone: west), "2026-12-31")
        var data = StepsData()
        try data.start(Sample.plan(), at: instant, premium: false)
        try Sample.knock(&data, at: instant, zone: east)
        try Sample.knock(&data, at: instant.addingTimeInterval(60), zone: west)
        try Sample.knock(&data, at: instant.addingTimeInterval(120), zone: west)
        let restored = try Transfer.decode(Transfer.backup(data))
        XCTAssertEqual(restored.steps(on: "2026-12-31"), 2)
        XCTAssertEqual(restored.steps(on: "2027-01-01"), 1)
        let december = try Sample.date(10, month: 12)
        let dec = MonthReport(restored, december)
        let jan = MonthReport(restored, Day.shift(december, by: 1))
        XCTAssertEqual(dec.count, 2)
        XCTAssertEqual(jan.count, 1)
        XCTAssertEqual(dec.count + jan.count, restored.totalSteps)
        XCTAssertEqual(dec.finished.count, 1)
        XCTAssertEqual(jan.finished.count, 0)
        XCTAssertEqual(dec.garden.piles, 1)
        XCTAssertEqual(jan.garden.pebbles, 1)
    }

    func testMonthlyCalendarCountsStepsStreaksCategoriesAndPiles() throws {
        let first = try Sample.date(1)
        var data = StepsData()
        var study = Sample.plan(5)
        study.category = .work
        try data.start(study, at: first, premium: false)
        for d in [1, 1, 2, 3, 6] { try Sample.knock(&data, at: Sample.date(d)) }
        try data.start(Sample.plan(2), at: Sample.date(8), premium: false)
        try Sample.knock(&data, at: Sample.date(8))
        let item = Placement(id: "moss", x: 0.25, y: 0.5)
        data.gardens["2026-05"] = [item]
        let may = MonthReport(data, first)
        XCTAssertEqual(may.days["2026-05-01"], 2)
        XCTAssertEqual(may.days.count, 5)
        XCTAssertEqual(may.count, 6)
        XCTAssertEqual(may.longest, 3)
        XCTAssertEqual(may.favorite, .work)
        XCTAssertEqual(may.finished.count, 1)
        XCTAssertEqual(may.garden.piles, 1)
        XCTAssertEqual(may.garden.pebbles, 1)
        XCTAssertEqual(may.garden.items, [item])
        let june = MonthReport(data, Day.shift(first, by: 1))
        XCTAssertTrue(june.days.isEmpty)
        XCTAssertTrue(june.garden.items.isEmpty)
        XCTAssertEqual(june.longest, 0)
        XCTAssertNil(june.favorite)
    }

    func testDayValidationAndStreaksCoverLeapDaysAndDST() {
        XCTAssertNil(Day.parse("2026-02-29"))
        XCTAssertNil(Day.parse("2024-2-29"))
        XCTAssertNil(Day.parse("2026-11-31"))
        XCTAssertNotNil(Day.parse("2024-02-29"))
        XCTAssertEqual(MonthReport.streak(["2024-02-28", "2024-02-29", "2024-03-01"]), 3)
        XCTAssertEqual(MonthReport.streak(["2026-03-07", "2026-03-08", "2026-03-09"]), 3)
        XCTAssertEqual(MonthReport.streak(["2026-10-31", "2026-11-01", "2026-11-02"]), 3)
        XCTAssertEqual(MonthReport.streak(["2026-12-31", "2027-01-01"]), 2)
    }

    func testGardenMilestonesAreDistinctAndIncreasing() {
        let kinds = Scenery.kinds
        XCTAssertGreaterThanOrEqual(kinds.count, 24)
        XCTAssertEqual(Set(kinds).count, kinds.count)
        XCTAssertTrue(Set(["pine", "lantern", "koi", "cat", "basin", "moss"]).isSubset(of: Set(kinds)))
        let counts = kinds.indices.map { StepsData.requirement($0) }
        XCTAssertEqual(counts.first, 1)
        XCTAssertEqual(counts, counts.sorted())
        XCTAssertEqual(Set(counts).count, counts.count)
    }
}

final class ReminderTests: XCTestCase {
    func testRestoredRemindersKeepTheirTimesThroughPendingAndRetry() throws {
        var data = StepsData()
        data.reminder = 660
        data.routines = [Routine(plan: Sample.plan(1), reminder: 780)]
        let restored = try Transfer.decode(Transfer.backup(data))
        XCTAssertEqual(Reminders.Permission(.notDetermined, attempted: false), .pending)
        XCTAssertEqual(Reminders.Permission(.notDetermined, attempted: true), .retry)
        XCTAssertEqual(Reminders.Permission(.denied, attempted: true), .denied)
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            XCTAssertEqual(Reminders.Permission(status, attempted: true), .enabled)
        }
        let notices = Reminders.plan(restored, from: try Sample.date(2), limit: 2)
        XCTAssertEqual(notices.map(\.date), try [11, 13].map { try Sample.date(2, hour: $0) })
    }

    func testClearedBackgroundDeliverySuppressesOnlyItsSourceAndLocalDay() throws {
        var data = StepsData()
        data.reminder = 540
        data.routines = [Routine(plan: Sample.plan(1), reminder: 660)]
        let notices = Reminders.plan(data, from: try Sample.date(4, hour: 8), limit: 2)
        let daily = try XCTUnwrap(notices.first)
        let scheduled = Dictionary(uniqueKeysWithValues: notices.map { ($0.id, $0.date) })
        let later = daily.date.addingTimeInterval(1800)
        let elapsed = Reminders.elapsedIDs(scheduled, pending: [:], at: later)
        XCTAssertEqual(elapsed, [daily.id])
        data.reminder = 600
        let next = Reminders.plan(data, from: later, limit: 2, delivered: Set(elapsed))
        XCTAssertEqual(next.map(\.date), [try Sample.date(4, hour: 11), try Sample.date(5, hour: 10)])
    }

    func testRescheduledAndCancelledRequestsDoNotCountAsDelivered() throws {
        let nine = try Sample.date(4)
        let ten = try Sample.date(4, hour: 10)
        let before = nine.addingTimeInterval(-60)
        let later = nine.addingTimeInterval(60)
        let original = ["daily": nine]
        XCTAssertTrue(Reminders.elapsedIDs(original, pending: [:], at: before).isEmpty)
        XCTAssertTrue(Reminders.elapsedIDs(original, pending: ["daily": ten], at: later).isEmpty)
        XCTAssertTrue(Reminders.elapsedIDs(["daily": ten], pending: [:], at: later).isEmpty)
        XCTAssertTrue(Reminders.elapsedIDs([:], pending: [:], at: later).isEmpty)
    }

    func testEachSourceGetsItsNextEligibleSlotBeforeSecondRound() throws {
        let now = try Sample.date(8)
        var data = StepsData()
        data.reminder = 660
        let daily = try XCTUnwrap(Reminders.plan(data, from: now, limit: 1).first)
        data.routines = (0..<63).map { _ in Routine(plan: Sample.plan(1), reminder: 600) }
        let notices = Reminders.plan(data, from: now, delivered: [daily.id])
        XCTAssertEqual(notices.count, 64)
        XCTAssertEqual(Set(notices.map(\.route)).count, 64)
        XCTAssertEqual(notices.last?.route, daily.route)
        XCTAssertEqual(notices.last?.date, try Sample.date(9, hour: 11))
        data.routines = Array(data.routines.prefix(1))
        let twoRounds = Reminders.plan(data, from: now, limit: 4, delivered: [daily.id])
        XCTAssertEqual(twoRounds.filter { $0.route == daily.route }.count, 2)
        XCTAssertEqual(twoRounds.map(\.date), twoRounds.map(\.date).sorted())
    }

    func testFeedbackSubjectIsOneLocalizedQueryItem() throws {
        let version = "1.0 & #2"
        let url = try XCTUnwrap(Feedback.url(version: version))
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.scheme, "mailto")
        XCTAssertEqual(parts.path, "2522855586@qq.com")
        XCTAssertEqual(parts.queryItems?.count, 1)
        XCTAssertEqual(parts.queryItems?.first?.name, "subject")
        XCTAssertEqual(parts.queryItems?.first?.value, fmt("%@ %@ 意见反馈", tr("一小步"), version))
    }

    func testDefaultOffAndPastTimesDoNotFireImmediately() throws {
        let now = try Sample.date(5, hour: 11)
        var data = StepsData()
        try data.saveRoutine(Sample.plan(), premium: false)
        XCTAssertTrue(Reminders.plan(data, from: now).isEmpty)
        data.reminder = 600
        XCTAssertTrue(Reminders.plan(data, from: now, limit: 0).isEmpty)
        let next = Reminders.plan(data, from: now, limit: 1)
        XCTAssertEqual(next.first?.date, try Sample.date(6, hour: 10))
        XCTAssertEqual(next.first?.route, "tinysteps://now")
    }

    func testOneStepSuppressesTodayOnlyForDailyAndItsOwnRoutine() throws {
        let now = try Sample.date(3)
        let first = Routine(plan: Sample.plan(2), reminder: 600)
        let second = Routine(plan: Sample.plan(), reminder: 660)
        var data = StepsData()
        data.routines = [first, second]
        data.reminder = 720
        try data.start(first.plan, routineID: first.id, at: now, premium: false)
        let before = Reminders.plan(data, from: now, limit: 3)
        XCTAssertEqual(before.map(\.date), try [10, 11, 12].map { try Sample.date(3, hour: $0) })
        let later = "tinysteps://routine/" + second.id.uuidString
        for i in 1...2 {
            try Sample.knock(&data, at: now.addingTimeInterval(Double(i * 60)))
            let notices = Reminders.plan(data, from: now, limit: 4)
            XCTAssertEqual(notices.first?.route, later)
            XCTAssertEqual(notices.first?.date, try Sample.date(3, hour: 11))
            let tomorrow = try [10, 11, 12].map { try Sample.date(4, hour: $0) }
            XCTAssertEqual(notices.dropFirst().map(\.date), tomorrow)
            XCTAssertEqual(notices.last?.route, "tinysteps://now")
        }
        XCTAssertNil(data.current)
    }

    func testUndoOnSameDayReenablesReminderUnlessAlreadyDelivered() throws {
        let now = try Sample.date(4)
        var data = StepsData()
        data.reminder = 600
        try data.start(Sample.plan(), at: now, premium: false)
        let first = try XCTUnwrap(Reminders.plan(data, from: now, limit: 1).first)
        try Sample.knock(&data, at: now)
        let run = try XCTUnwrap(data.current)
        try data.undo(run)
        XCTAssertEqual(Reminders.plan(data, from: now, limit: 1).first?.id, first.id)
        let delivered = Reminders.plan(data, from: now, limit: 1, delivered: [first.id])
        XCTAssertEqual(delivered.first?.date, try Sample.date(5, hour: 10))
    }

    func testRewindingClockAfterDeliveryDoesNotRepeatTheSameLocalDay() throws {
        let east = Day.calendar(try XCTUnwrap(TimeZone(secondsFromGMT: 9 * 3600)))
        let west = Day.calendar(try XCTUnwrap(TimeZone(secondsFromGMT: 8 * 3600)))
        let now = try Sample.date(9, hour: 8, in: east)
        var data = StepsData()
        data.reminder = 540
        let shown = try XCTUnwrap(Reminders.plan(data, from: now, limit: 1, calendar: east).first)
        let later = shown.date.addingTimeInterval(300)
        let shifted = Reminders.plan(data, from: later, limit: 1, calendar: west)
        XCTAssertEqual(shifted.first?.id, shown.id)
        let next = Reminders.plan(data, from: later, limit: 1, delivered: [shown.id], calendar: west)
        XCTAssertEqual(next.first?.date, try Sample.date(10, hour: 9, in: west))
    }

    func testSpringAndAutumnChangesPreserveLocalHour() throws {
        let la = Day.calendar(try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles")))
        var data = StepsData()
        data.reminder = 540
        for (month, day, hours) in [(3, 7, 23), (10, 31, 25)] {
            let now = try Sample.date(day, month: month, hour: 8, in: la)
            let notices = Reminders.plan(data, from: now, limit: 2, calendar: la)
            let first = try XCTUnwrap(notices.first?.date)
            let last = try XCTUnwrap(notices.last?.date)
            XCTAssertEqual(la.component(.hour, from: first), 9)
            XCTAssertEqual(la.component(.hour, from: last), 9)
            XCTAssertEqual(last.timeIntervalSince(first), Double(hours * 3600))
        }
    }

    func testQueueNeverExceedsSystemLimitAndSortsByTime() throws {
        let now = try Sample.date(28, hour: 6)
        var data = StepsData()
        for i in 0..<70 {
            data.routines.append(Routine(plan: Sample.plan(1), reminder: 600 - i))
        }
        let list = Reminders.plan(data, from: now, limit: 100)
        XCTAssertEqual(list.count, 64)
        XCTAssertEqual(Set(list.map(\.id)).count, 64)
        XCTAssertEqual(list.map(\.date), list.map(\.date).sorted())
        XCTAssertEqual(list.first?.date, now.addingTimeInterval(Double((531 - 360) * 60)))
        XCTAssertEqual(Reminders.plan(data, from: now, limit: 5).count, 5)
    }
}
