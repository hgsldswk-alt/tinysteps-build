import Foundation
import UserNotifications
import XCTest
@testable import TinySteps

final class AcceptanceBoundaryTests: XCTestCase {
    private func calendar(_ name: String) throws -> Calendar {
        Day.calendar(try XCTUnwrap(TimeZone(identifier: name)))
    }

    private func instant(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value))
    }

    private func request(_ notice: Reminders.Notice, _ calendar: Calendar, route: String? = nil) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.userInfo = ["route": route ?? notice.route]
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: notice.date)
        parts.calendar = calendar
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return UNNotificationRequest(identifier: notice.id, content: content, trigger: trigger)
    }

    func testClockPickerRoundTripsEveryWallMinuteRegardlessOfLocalTransition() {
        for minute in 0..<1440 {
            let picked = ReminderClock.date(minute)
            XCTAssertEqual(ReminderClock.minute(picked), minute)
            XCTAssertEqual(ReminderClock.minute(picked.addingTimeInterval(86400)), minute)
        }
    }

    func testNewYearTapMustStillBelongToTheCurrentLocalDay() throws {
        let east = try calendar("Asia/Tokyo")
        let west = try calendar("America/Los_Angeles")
        let now = try instant("2026-12-31T14:58:00Z")
        let midnight = try instant("2026-12-31T15:00:00Z")
        var data = StepsData()
        data.routines = [Routine(plan: Sample.plan(), reminder: 1439)]
        let notice = try XCTUnwrap(Reminders.plan(data, from: now, limit: 1, calendar: east).first)
        let old = request(notice, east)
        XCTAssertTrue(Reminders.isCurrent(old, in: data, at: notice.date, calendar: east))
        XCTAssertFalse(Reminders.isCurrent(old, in: data, at: midnight, calendar: east))
        let next = try XCTUnwrap(Reminders.plan(data, from: midnight, limit: 1, calendar: east).first)
        XCTAssertNotEqual(next.id, notice.id)
        XCTAssertFalse(Reminders.isCurrent(request(next, east), in: data, at: midnight, calendar: west))
    }

    func testRetimingOneOfTwoSameMinuteRoutinesInvalidatesOnlyItsOldTap() throws {
        let zone = try calendar("Asia/Kathmandu")
        let now = try instant("2026-12-30T23:44:59Z")
        let plan = try XCTUnwrap(Catalog.plans(language: "ja").first { $0.id == "wake" })
        let a = Routine(plan: plan.copy(), reminder: 330)
        let b = Routine(plan: plan.copy(), reminder: 330)
        var data = StepsData()
        data.routines = [a, b]
        let pair = Reminders.plan(data, from: now, limit: 2, calendar: zone)
        let first = try XCTUnwrap(pair.first { $0.route.hasSuffix(a.id.uuidString) })
        let second = try XCTUnwrap(pair.first { $0.route.hasSuffix(b.id.uuidString) })
        let old = request(first, zone)
        let untouched = request(second, zone)
        XCTAssertTrue(Reminders.isCurrent(old, in: data, at: first.date, calendar: zone))
        XCTAssertFalse(Reminders.isCurrent(request(first, zone, route: second.route), in: data, at: first.date, calendar: zone))
        data.routines[0].reminder = 350
        XCTAssertFalse(Reminders.isCurrent(old, in: data, at: first.date, calendar: zone))
        XCTAssertTrue(Reminders.isCurrent(untouched, in: data, at: first.date, calendar: zone))
        try data.start(b.plan, routineID: b.id, at: now, premium: false)
        try Sample.knock(&data, at: first.date, zone: zone.timeZone)
        XCTAssertFalse(Reminders.isCurrent(untouched, in: data, at: first.date, calendar: zone))
        data.routines[0].reminder = nil
        XCTAssertFalse(Reminders.isCurrent(old, in: data, at: first.date, calendar: zone))
    }

    func testSpringGapUsesResolvedHourWithoutChangingPickerOrTomorrow() throws {
        let la = try calendar("America/Los_Angeles")
        var data = StepsData()
        data.reminder = ReminderClock.minute(ReminderClock.date(150))
        let notices = Reminders.plan(data, from: try instant("2026-03-08T09:59:59Z"), limit: 2, calendar: la)
        let gap = try XCTUnwrap(notices.first)
        XCTAssertEqual(gap.date, try instant("2026-03-08T10:00:00Z"))
        XCTAssertTrue(Reminders.isCurrent(request(gap, la), in: data, at: gap.date, calendar: la))
        XCTAssertEqual(notices.last?.date, try instant("2026-03-09T09:30:00Z"))
        XCTAssertEqual(data.reminder, 150)
    }

    @MainActor
    func testGardenDragCannotOverwriteAnotherMonthOrReplayAnOldPosition() async throws {
        let store = StepsStore(arguments: ["-demo", "empty"])
        let december = try Sample.date(31, month: 12)
        let january = Day.shift(december, by: 1)
        let moss = Placement(id: "moss", x: 0.2, y: 0.3)
        let pine = Placement(id: "pine", x: 0.6, y: 0.7)
        store.data.gardens = ["2026-12": [moss, pine], "2027-01": [moss]]
        let before = store.data
        store.month = january
        store.moveOrnament(moss, in: "2026-12", x: 0.8, y: 0.8)
        XCTAssertEqual(store.data, before)
        store.month = december
        store.moveOrnament(moss, in: "2026-12", x: 0.8, y: 0.8)
        let moved = store.data
        XCTAssertEqual(moved.gardens["2026-12"], [Placement(id: "moss", x: 0.8, y: 0.8), pine])
        XCTAssertEqual(moved.gardens["2027-01"], [moss])
        store.moveOrnament(moss, in: "2026-12", x: 0.4, y: 0.5)
        XCTAssertEqual(store.data, moved)
        XCTAssertEqual(store.alert, Problem.stale.localizedDescription)
        XCTAssertEqual(try Transfer.decode(Transfer.backup(moved)), moved)
    }

    func testPartialLibraryFieldsWithoutSchemaAreNotTemplatesOrCodes() throws {
        let desk = try XCTUnwrap(Catalog.plans(language: "ja").first { $0.id == "desk" })
        let bytes = try Transfer.template(desk)
        let valid = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        for key in ["runs", "routines", "reminder", "gardens", "custom", "overrides", "hidden", "recent",
                    "focusedID", "lastCompletion", "theme", "haptics"] {
            var mixed = valid
            mixed[key] = NSNull()
            let bad = try JSONSerialization.data(withJSONObject: mixed)
            XCTAssertThrowsError(try Transfer.importPlan(bad), key)
            XCTAssertThrowsError(try Transfer.fromCode("tinysteps:1:" + bad.base64EncodedString()), key)
        }
        var library = StepsData()
        try library.saveRoutine(desk, premium: false)
        library.reminder = 150
        let restored = try Transfer.decode(Transfer.backup(library))
        XCTAssertEqual(restored, library)
        let recipient = try Transfer.importPlan(bytes)
        let reply = try Transfer.fromCode(Transfer.code(recipient))
        XCTAssertEqual(reply.steps.map(\.title), desk.steps.map(\.title))
        XCTAssertNotEqual(reply.id, recipient.id)
    }
}
