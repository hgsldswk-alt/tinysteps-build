import Foundation
import XCTest
@testable import TinySteps

final class ReminderBoundaryTests: XCTestCase {
    func testHostedRemindersUseTheIsolatedAppBranch() {
        XCTAssertEqual(ProcessInfo.processInfo.environment["TINYSTEPS_UNIT_HOST"], "1", "Check the generated unit-test scheme.")
        XCTAssertTrue(unitTestHost, "Run these tests with the TinySteps unit-test host, not the live app.")
    }

    private enum Source: String {
        case wake = "00000000-0000-4000-8000-000000000001"
        case brush = "00000000-0000-4000-8000-000000000002"
        case daily = "daily"

        func id(_ day: String) -> String { "tinysteps.reminder.\(day).\(rawValue)" }
        var route: String { self == .daily ? "tinysteps://now" : "tinysteps://routine/" + rawValue }
    }

    private typealias Slot = (day: String, source: Source, utc: String)

    private func calendar(_ identifier: String) throws -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = try XCTUnwrap(TimeZone(identifier: identifier))
        return result
    }

    private func utc(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value), value)
    }

    private func assertPlan(_ data: StepsData, in calendar: Calendar, from instant: String,
                            delivered: Set<String> = [], expected: [Slot],
                            file: StaticString = #filePath, line: UInt = #line) throws {
        let now = try utc(instant)
        let notices = Reminders.plan(data, from: now, limit: expected.count,
                                     delivered: delivered, calendar: calendar)
        let dates = try expected.map { try utc($0.utc) }
        XCTAssertEqual(notices.map(\.date), dates, instant, file: file, line: line)
        XCTAssertEqual(notices.map(\.id), expected.map { $0.source.id($0.day) }, instant, file: file, line: line)
        XCTAssertEqual(notices.map(\.route), expected.map { $0.source.route }, instant, file: file, line: line)

        var routesByDay: [Date: Set<String>] = [:]
        for notice in notices {
            let day = calendar.startOfDay(for: notice.date)
            XCTAssertTrue(routesByDay[day, default: []].insert(notice.route).inserted,
                          "Duplicate source on local day: \(notice.id)", file: file, line: line)
            XCTAssertGreaterThan(notice.date, now, notice.id, file: file, line: line)
            XCTAssertFalse(delivered.contains(notice.id), notice.id, file: file, line: line)
            if notice.route == Source.wake.route {
                XCTAssertEqual(notice.title, "ベッドから起きる", file: file, line: line)
            } else if notice.route == Source.brush.route {
                XCTAssertEqual(notice.title, "歯を磨く", file: file, line: line)
            }
        }
    }

    private func morning() throws -> StepsData {
        let catalog = Catalog.plans(language: "ja")
        XCTAssertEqual(catalog.count, 84)
        var data = StepsData()
        data.reminder = 330
        for (key, source) in [("wake", Source.wake), ("brush", Source.brush)] {
            let plan = try XCTUnwrap(catalog.first { $0.id == key })
            try data.saveRoutine(plan, premium: false)
            let i = try XCTUnwrap(data.routines.firstIndex { $0.plan.title == plan.title })
            data.routines[i].id = try XCTUnwrap(UUID(uuidString: source.rawValue))
            data.routines[i].reminder = 330
        }
        return data
    }

    func testTokyoNewYearMidnightUsesLocalIDAndExcludesTheExactInstant() throws {
        let tokyo = try calendar("Asia/Tokyo")
        var data = StepsData()
        data.reminder = 0
        let afterNewYear: [Slot] = [
            ("2027-01-02", .daily, "2027-01-01T15:00:00Z"),
            ("2027-01-03", .daily, "2027-01-02T15:00:00Z")
        ]
        try assertPlan(data, in: tokyo, from: "2026-12-31T14:59:59Z",
                       delivered: [Source.daily.id("2026-12-31")], expected: [
            ("2027-01-01", .daily, "2026-12-31T15:00:00Z"),
            ("2027-01-02", .daily, "2027-01-01T15:00:00Z")
        ])
        try assertPlan(data, in: tokyo, from: "2026-12-31T14:59:59Z",
                       delivered: [Source.daily.id("2027-01-01")], expected: afterNewYear)
        try assertPlan(data, in: tokyo, from: "2026-12-31T15:00:00Z", expected: afterNewYear)
    }

    func testLosAngelesSpringGapUsesNextValidTimeThenRestoresTheMinute() throws {
        let la = try calendar("America/Los_Angeles")
        var data = StepsData()
        data.reminder = 120
        try assertPlan(data, in: la, from: "2026-03-08T09:59:59Z", expected: [
            ("2026-03-08", .daily, "2026-03-08T10:00:00Z"),
            ("2026-03-09", .daily, "2026-03-09T09:00:00Z")
        ])
        data.reminder = 150
        try assertPlan(data, in: la, from: "2026-03-08T09:59:59Z", expected: [
            ("2026-03-08", .daily, "2026-03-08T10:00:00Z"),
            ("2026-03-09", .daily, "2026-03-09T09:30:00Z")
        ])
    }

    func testLosAngelesFoldSelectsOnlyTheFirstOneThirty() throws {
        let la = try calendar("America/Los_Angeles")
        for instant in ["2026-11-01T08:30:00Z", "2026-11-01T09:30:00Z"] {
            let local = la.dateComponents([.hour, .minute], from: try utc(instant))
            XCTAssertEqual(local.hour, 1)
            XCTAssertEqual(local.minute, 30)
        }
        var data = StepsData()
        data.reminder = 90
        try assertPlan(data, in: la, from: "2026-11-01T08:15:00Z", expected: [
            ("2026-11-01", .daily, "2026-11-01T08:30:00Z"),
            ("2026-11-02", .daily, "2026-11-02T09:30:00Z")
        ])

        let nextDays: [Slot] = [
            ("2026-11-02", .daily, "2026-11-02T09:30:00Z"),
            ("2026-11-03", .daily, "2026-11-03T09:30:00Z")
        ]
        try assertPlan(data, in: la, from: "2026-11-01T09:15:00Z", expected: nextDays)
        try assertPlan(data, in: la, from: "2026-11-01T09:15:00Z",
                       delivered: [Source.daily.id("2026-11-01")], expected: nextDays)
    }

    func testRetimingAfterTheFirstOneThirtyCannotReopenADeliveredDay() throws {
        let la = try calendar("America/Los_Angeles")
        var data = StepsData()
        data.reminder = 90
        try assertPlan(data, in: la, from: "2026-11-01T08:29:59Z", expected: [
            ("2026-11-01", .daily, "2026-11-01T08:30:00Z")
        ])
        data.reminder = 125
        try assertPlan(data, in: la, from: "2026-11-01T09:15:00Z", expected: [
            ("2026-11-01", .daily, "2026-11-01T10:05:00Z"),
            ("2026-11-02", .daily, "2026-11-02T10:05:00Z")
        ])
        try assertPlan(data, in: la, from: "2026-11-01T09:15:00Z",
                       delivered: [Source.daily.id("2026-11-01")], expected: [
            ("2026-11-02", .daily, "2026-11-02T10:05:00Z"),
            ("2026-11-03", .daily, "2026-11-03T10:05:00Z")
        ])
    }

    func testLordHoweHalfHourGapEndsAtTwoThirty() throws {
        let island = try calendar("Australia/Lord_Howe")
        var data = StepsData()
        data.reminder = 120
        try assertPlan(data, in: island, from: "2026-10-03T15:29:59Z", expected: [
            ("2026-10-04", .daily, "2026-10-03T15:30:00Z"),
            ("2026-10-05", .daily, "2026-10-04T15:00:00Z")
        ])
        data.reminder = 150
        try assertPlan(data, in: island, from: "2026-10-03T15:29:59Z", expected: [
            ("2026-10-04", .daily, "2026-10-03T15:30:00Z"),
            ("2026-10-05", .daily, "2026-10-04T15:30:00Z")
        ])
    }

    func testKathmanduSameMinuteRoutinesAndDailyKeepTheirSlotsOnReplanning() throws {
        let nepal = try calendar("Asia/Kathmandu")
        var data = try morning()
        let bothDays: [Slot] = [
            ("2026-12-31", .wake,  "2026-12-30T23:45:00Z"),
            ("2026-12-31", .brush, "2026-12-30T23:45:00Z"),
            ("2026-12-31", .daily, "2026-12-30T23:45:00Z"),
            ("2027-01-01", .wake,  "2026-12-31T23:45:00Z"),
            ("2027-01-01", .brush, "2026-12-31T23:45:00Z"),
            ("2027-01-01", .daily, "2026-12-31T23:45:00Z")
        ]
        for _ in 0..<2 {
            try assertPlan(data, in: nepal, from: "2026-12-30T23:30:00Z", expected: bothDays)
        }
        data.routines.reverse()
        try assertPlan(data, in: nepal, from: "2026-12-30T23:44:59Z", expected: bothDays)
    }

    func testRoutineRetimeAcrossUTCMidnightSuppressesOnlyTheDeliveredPeer() throws {
        let nepal = try calendar("Asia/Kathmandu")
        var data = try morning()
        data.reminder = nil
        try assertPlan(data, in: nepal, from: "2026-12-30T23:44:59Z", expected: [
            ("2026-12-31", .wake,  "2026-12-30T23:45:00Z"),
            ("2026-12-31", .brush, "2026-12-30T23:45:00Z")
        ])
        for i in data.routines.indices { data.routines[i].reminder = 350 }
        let later = "2026-12-30T23:46:00Z" // 05:31 local, new time 05:50.
        try assertPlan(data, in: nepal, from: later, expected: [
            ("2026-12-31", .wake,  "2026-12-31T00:05:00Z"),
            ("2026-12-31", .brush, "2026-12-31T00:05:00Z"),
            ("2027-01-01", .wake,  "2027-01-01T00:05:00Z")
        ])
        let remaining: [Slot] = [
            ("2026-12-31", .brush, "2026-12-31T00:05:00Z"),
            ("2027-01-01", .wake,  "2027-01-01T00:05:00Z"),
            ("2027-01-01", .brush, "2027-01-01T00:05:00Z")
        ]
        for now in [later, "2026-12-31T00:04:59Z"] {
            try assertPlan(data, in: nepal, from: now, delivered: [Source.wake.id("2026-12-31")],
                           expected: remaining)
        }
    }

    func testBackupRestoresLocalProgressAndKeepsDeliveryAnIndependentInput() throws {
        let nepal = try calendar("Asia/Kathmandu")
        var data = try morning()
        let wake = try XCTUnwrap(data.routines.first { $0.id.uuidString == Source.wake.rawValue })
        let run = try data.start(wake.plan, routineID: wake.id, at: utc("2026-12-30T23:20:00Z"), premium: false)
        let revision = try XCTUnwrap(data.current?.revision)
        try data.advance(id: run, revision: revision, skip: false,
                         at: utc("2026-12-30T23:25:00Z"), zone: nepal.timeZone)

        let brush = try XCTUnwrap(data.routines.firstIndex { $0.id.uuidString == Source.brush.rawValue })
        data.routines[brush].reminder = 320
        try assertPlan(data, in: nepal, from: "2026-12-30T23:30:00Z", expected: [
            ("2026-12-31", .brush, "2026-12-30T23:35:00Z")
        ])
        data.routines[brush].reminder = 350
        let restored = try Transfer.decode(Transfer.backup(data))
        XCTAssertEqual(restored.current?.routineID?.uuidString, Source.wake.rawValue)
        XCTAssertEqual(restored.current?.done.first?.step.title, "掛け布団を少しめくる")
        XCTAssertEqual(restored.steps(on: "2026-12-31"), 1)
        XCTAssertEqual(restored.steps(on: "2026-12-30"), 0)
        XCTAssertEqual(restored.reminder, 330)
        XCTAssertEqual(restored.routines.compactMap(\.reminder).sorted(), [330, 350])

        let tomorrow: [Slot] = [
            ("2027-01-01", .wake,  "2026-12-31T23:45:00Z"),
            ("2027-01-01", .daily, "2026-12-31T23:45:00Z"),
            ("2027-01-01", .brush, "2027-01-01T00:05:00Z")
        ]
        let now = "2026-12-30T23:36:00Z"
        let today: Slot = ("2026-12-31", .brush, "2026-12-31T00:05:00Z")
        let following: Slot = ("2027-01-02", .wake, "2027-01-01T23:45:00Z")
        try assertPlan(restored, in: nepal, from: now, expected: [today] + tomorrow)
        try assertPlan(restored, in: nepal, from: now,
                       delivered: [Source.brush.id("2026-12-31")], expected: tomorrow + [following])
    }
}
