import Foundation
import UserNotifications
import XCTest
@testable import TinySteps

final class LordHoweFoldTests: XCTestCase {
    private func island() throws -> Calendar {
        Day.calendar(try XCTUnwrap(TimeZone(identifier: "Australia/Lord_Howe")))
    }

    private func utc(_ text: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: text))
    }

    func testHalfHourFoldNeverReopensTodaysFirstSlot() throws {
        let calendar = try island()
        var data = StepsData()
        data.reminder = 105
        let first = try utc("2026-04-04T14:45:00Z")
        let second = try utc("2026-04-04T15:15:00Z")
        let tomorrow = try utc("2026-04-05T15:15:00Z")
        let following = try utc("2026-04-06T15:15:00Z")
        for date in [first, second] {
            XCTAssertEqual(calendar.component(.hour, from: date), 1)
            XCTAssertEqual(calendar.component(.minute, from: date), 45)
        }
        XCTAssertEqual(calendar.timeZone.secondsFromGMT(for: first), 39600)
        XCTAssertEqual(calendar.timeZone.secondsFromGMT(for: second), 37800)

        let initial = Reminders.plan(data, from: first.addingTimeInterval(-1), limit: 2, calendar: calendar)
        XCTAssertEqual(initial.map(\.date), [first, tomorrow])
        XCTAssertEqual(initial.map(\.id), ["tinysteps.reminder.2026-04-05.daily",
                                          "tinysteps.reminder.2026-04-06.daily"])
        let delivered = try XCTUnwrap(initial.first).id
        let checkpoints = [first, try utc("2026-04-04T14:59:59Z"), try utc("2026-04-04T15:00:00Z"),
                           try utc("2026-04-04T15:05:00Z"), second.addingTimeInterval(-1), second]
        for now in checkpoints {
            let plan = Reminders.plan(data, from: now, limit: 2, calendar: calendar)
            XCTAssertEqual(plan.map(\.date), [tomorrow, following], "Replanned at \(now)")
            XCTAssertEqual(plan.map(\.id), ["tinysteps.reminder.2026-04-06.daily",
                                           "tinysteps.reminder.2026-04-07.daily"])
        }
        data.reminder = 125
        let afterFold = try utc("2026-04-04T15:05:00Z")
        let open = Reminders.plan(data, from: afterFold, limit: 1, calendar: calendar)
        let suppressed = Reminders.plan(data, from: afterFold, limit: 1,
                                        delivered: [delivered], calendar: calendar)
        XCTAssertEqual(open.first?.date, try utc("2026-04-04T15:35:00Z"))
        XCTAssertEqual(open.first?.id, delivered)
        XCTAssertEqual(suppressed.first?.date, try utc("2026-04-05T15:35:00Z"))
        XCTAssertEqual(suppressed.first?.id, "tinysteps.reminder.2026-04-06.daily")
    }

    func testUpcomingSystemTriggerResolvesToThePlannedFirstInstant() throws {
        let calendar = try island()
        let zone = calendar.timeZone
        var cursor = Date().addingTimeInterval(86400)
        var fold: Date?
        for _ in 0..<3 {
            let change = try XCTUnwrap(zone.nextDaylightSavingTimeTransition(after: cursor))
            let before = zone.secondsFromGMT(for: change.addingTimeInterval(-1))
            let after = zone.secondsFromGMT(for: change.addingTimeInterval(1))
            if before - after == 1800 {
                fold = change
                break
            }
            cursor = change.addingTimeInterval(1)
        }
        let change = try XCTUnwrap(fold)
        let first = change.addingTimeInterval(-900)
        let second = change.addingTimeInterval(900)
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var parts = calendar.dateComponents(fields, from: first)
        XCTAssertEqual(parts, calendar.dateComponents(fields, from: second))
        var data = StepsData()
        data.reminder = 105
        let notice = try XCTUnwrap(Reminders.plan(data, from: first.addingTimeInterval(-1),
                                                   limit: 1, calendar: calendar).first)
        XCTAssertEqual(notice.date, first)
        parts.calendar = calendar
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        let resolved = try XCTUnwrap(trigger.nextTriggerDate())
        XCTAssertEqual(resolved, notice.date)
        XCTAssertNotEqual(resolved, second)
    }
}
