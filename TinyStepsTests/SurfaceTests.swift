import Foundation
import XCTest
@testable import TinySteps

final class SurfaceTests: XCTestCase {
    func testExternalNavigationProtectsDraftsEvenUnderAPreview() throws {
        let now = IncomingLink(url: try XCTUnwrap(URL(string: "tinysteps://now")), notification: false)
        let routine = IncomingLink(url: try XCTUnwrap(URL(string: "tinysteps://routine/\(UUID())")), notification: true)
        let plan = Sample.plan()
        XCTAssertTrue(now.needsConfirmation(in: [.compose]))
        XCTAssertTrue(routine.needsConfirmation(in: [.editor(plan, .active(UUID(), UUID())), .card(plan)]))
        XCTAssertTrue(now.needsConfirmation(in: [.library(nil), .editor(plan, .preview)]))
        XCTAssertFalse(routine.needsConfirmation(in: [.routines]))
        XCTAssertFalse(now.needsConfirmation(in: []))
    }

    func testOldRevocationCannotOverrideReplacementInCurrentEntitlements() {
        var current = UnlockStatus.valid
        current = current.resolving(revocation: true)
        XCTAssertEqual(current, .valid)
        var revokedFirst = UnlockStatus.absent.resolving(revocation: true)
        XCTAssertEqual(revokedFirst, .revoked)
        revokedFirst.include(.valid)
        XCTAssertEqual(revokedFirst, .valid)
        XCTAssertEqual(UnlockStatus.unverified.resolving(revocation: true), .unverified)
        XCTAssertEqual(UnlockStatus.absent.resolving(revocation: false), .absent)
    }

    func testRerunMutesItsRoutineTodayButNotTomorrow() throws {
        let routine = Routine(plan: Sample.plan(1), reminder: 600)
        var data = StepsData()
        data.routines = [routine]
        let yesterday = try Sample.date(4)
        try data.start(routine.plan, routineID: routine.id, at: yesterday, premium: false)
        try Sample.knock(&data, at: yesterday)
        let finished = try XCTUnwrap(data.runs.first)
        let today = try Sample.date(5)
        try data.start(finished.plan, routineID: finished.routineID, at: today, premium: false)
        try Sample.knock(&data, at: today)
        XCTAssertEqual(Reminders.plan(data, from: today, limit: 1).first?.date, try Sample.date(6, hour: 10))
        data.deleteRoutine(routine.id)
        try data.start(finished.plan, routineID: finished.routineID, at: today, premium: false)
        XCTAssertNil(data.current?.routineID)
    }

    func testDeletingAndRebindingRoutineRestoresReminderSuppression() throws {
        let today = try Sample.date(5)
        let old = Routine(plan: Sample.plan(), reminder: 600)
        var data = StepsData()
        data.routines = [old]
        try data.start(old.plan, routineID: old.id, at: today, premium: false)
        data.deleteRoutine(old.id)
        XCTAssertNil(data.current?.routineID)
        let plan = try XCTUnwrap(data.current?.plan)
        data.runs[0].routineID = old.id
        try data.saveRoutine(plan, premium: false)
        data.routines[0].reminder = 660
        XCTAssertEqual(data.current?.routineID, data.routines[0].id)
        try Sample.knock(&data, at: today)
        let next = try XCTUnwrap(Reminders.plan(data, from: today, limit: 1).first)
        XCTAssertEqual(next.date, try Sample.date(6, hour: 11))
        XCTAssertEqual(next.route, "tinysteps://routine/" + data.routines[0].id.uuidString)
    }

    func testMonthNavigationIncludesLaterLocalMarksAndGardenLayouts() throws {
        let east = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let west = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let instant = try Sample.date(31, month: 12, hour: 8, in: Day.calendar(west))
        let december = try Sample.date(15, month: 12)
        var data = StepsData()
        XCTAssertEqual(data.latestMonth(asOf: december), "2026-12")
        try data.start(Sample.plan(2), at: instant, premium: false)
        try Sample.knock(&data, at: instant, zone: east)
        try Sample.knock(&data, at: instant.addingTimeInterval(60), zone: west)
        XCTAssertEqual(data.latestMonth(asOf: december), "2027-01")
        XCTAssertEqual(MonthReport(data, Day.shift(december, by: 1)).count, 1)
        data.gardens["2027-02"] = [Placement(id: "moss", x: 0.2, y: 0.3)]
        XCTAssertEqual(data.latestMonth(asOf: december), "2027-02")
        XCTAssertEqual(data.latestMonth(asOf: Day.shift(december, by: 3)), "2027-03")
    }

    func testFocusPreservesFractionalSecondsAcrossPauses() {
        let start = ContinuousClock().now
        var timer = FocusCountdown(seconds: 2, at: start)
        timer.pause(at: start.advanced(by: .milliseconds(500)))
        XCTAssertEqual(timer.remaining, .milliseconds(1500))
        XCTAssertEqual(timer.displaySeconds, 2)
        XCTAssertEqual(timer.progress, 0.75)
        XCTAssertNil(timer.deadline)
        let later = start.advanced(by: .seconds(60))
        timer.resume(at: later)
        timer.pause(at: later.advanced(by: .milliseconds(500)))
        XCTAssertEqual(timer.displaySeconds, 1)
        XCTAssertEqual(timer.progress, 0.5)
        timer.resume(at: later.advanced(by: .seconds(2)))
        XCTAssertTrue(timer.update(at: later.advanced(by: .seconds(3))))
        XCTAssertEqual(timer.progress, 0)
        XCTAssertFalse(timer.update(at: later.advanced(by: .seconds(4))))
    }

    func testFocusSilentCatchUpConsumesExpiryAndClearsDeadline() {
        let start = ContinuousClock().now
        var timer = FocusCountdown(seconds: 120, at: start)
        timer.update(at: start.advanced(by: .seconds(-600)))
        XCTAssertEqual(timer.displaySeconds, 120)
        XCTAssertEqual(timer.progress, 1)
        let foreground = start.advanced(by: .seconds(150))
        timer.update(at: foreground)
        XCTAssertNil(timer.deadline)
        XCTAssertEqual(timer.displaySeconds, 0)
        XCTAssertFalse(timer.update(at: foreground.advanced(by: .milliseconds(250))))
    }

    func testWidgetActionsInvalidateThePendingFocusNotice() throws {
        var data = StepsData()
        try data.start(Sample.plan(2), premium: false)
        let run = try XCTUnwrap(data.current)
        let key = FocusNotice.identifier(run.id, run.revision)
        XCTAssertTrue(FocusNotice.isCurrent(key, in: data))
        data.haptics = false
        XCTAssertFalse(FocusNotice.isCurrent(key, in: data))
        data.haptics = true
        for skip in [false, true] {
            var edited = data
            try edited.advance(id: run.id, revision: run.revision, skip: skip)
            XCTAssertFalse(FocusNotice.isCurrent(key, in: edited))
        }
    }

    func testHomeFillsHiddenShortcutsFromVisibleTemplates() throws {
        var data = StepsData()
        let defaults = ["desk", "dishes", "reply", "wake", "report", "water"]
        XCTAssertEqual(data.homeChoices.map(\.id), defaults)
        data.hidden = Set(defaults)
        let replacement = try XCTUnwrap(data.visible.last)
        data.recent = ["desk", replacement.id]
        let choices = data.homeChoices.map(\.id)
        XCTAssertEqual(choices.first, replacement.id)
        XCTAssertEqual(Set(choices).count, 6)
        XCTAssertTrue(data.hidden.isDisjoint(with: choices))
        data.hidden = Set(Catalog.all.map(\.id)).subtracting([replacement.id])
        XCTAssertEqual(data.homeChoices, [replacement])
    }

    func testWidgetAndLiveActivityAgreeAfterSkipCompletionAndUndo() throws {
        let now = try Sample.date(12)
        var data = StepsData()
        let id = try data.start(Sample.plan(4), at: now, premium: false)
        let original = try XCTUnwrap(data.current)
        let entry = StepEntry(data: data, date: now)
        XCTAssertFalse(entry.unavailable)
        XCTAssertEqual(entry.journeyID, id)
        XCTAssertEqual(entry.today, 0)
        XCTAssertEqual(entry.following, ["Step 2", "Step 3"])
        let live = try XCTUnwrap(StepLiveAttributes.snapshot(original))
        XCTAssertEqual(entry.step, live)
        XCTAssertEqual(live.step, "Step 1")
        XCTAssertEqual(live.title, original.title)
        XCTAssertEqual(live.minutes, 1)
        XCTAssertEqual(live.remaining, 4)
        let payload = try JSONEncoder().encode(live)
        XCTAssertLessThan(payload.count, 4096)
        XCTAssertEqual(try JSONDecoder().decode(StepLiveAttributes.ContentState.self, from: payload), live)
        try data.advance(id: id, revision: live.revision, skip: true)
        let moved = StepEntry(data: data, date: now)
        XCTAssertEqual(moved.step?.step, "Step 2")
        XCTAssertEqual(moved.following, ["Step 3", "Step 4"])
        XCTAssertEqual(moved.today, 0)
        XCTAssertNotEqual(moved.step?.revision, live.revision)
        XCTAssertThrowsError(try data.advance(id: id, revision: live.revision, skip: false))
        try Sample.knock(&data, at: now)
        let changed = StepEntry(data: data, date: now)
        XCTAssertEqual(changed.step?.step, "Step 3")
        XCTAssertEqual(changed.following, ["Step 4", "Step 1"])
        XCTAssertEqual(changed.step?.remaining, 3)
        XCTAssertEqual(changed.today, 1)
        XCTAssertEqual(changed.garden.pebbles, 1)
        XCTAssertEqual(changed.garden.piles, 0)
        for _ in 0..<3 { try Sample.knock(&data, at: now) }
        let completed = try XCTUnwrap(data.runs.first)
        let finished = StepEntry(data: data, date: now)
        XCTAssertNil(StepLiveAttributes.snapshot(completed))
        XCTAssertNil(finished.step)
        XCTAssertTrue(finished.following.isEmpty)
        XCTAssertEqual(finished.today, 4)
        XCTAssertEqual(finished.garden.piles, 1)
        XCTAssertEqual(finished.garden.pebbles, 0)
        try data.undo(completed)
        let reopened = StepEntry(data: data, date: now)
        XCTAssertEqual(reopened.journeyID, id)
        XCTAssertEqual(reopened.step?.step, "Step 1")
        XCTAssertEqual(reopened.step?.remaining, 1)
        XCTAssertEqual(reopened.today, 3)
        XCTAssertEqual(reopened.garden.pebbles, 3)
        XCTAssertEqual(reopened.garden.piles, 0)
    }

    func testWidgetDistinguishesReadFailureFromEmptyAndResetsAtMidnight() throws {
        let now = try Sample.date(31, hour: 23)
        XCTAssertTrue(StepEntry(data: nil, date: now).unavailable)
        var data = StepsData()
        let blank = StepEntry(data: data, date: now)
        XCTAssertFalse(blank.unavailable)
        XCTAssertNil(blank.journeyID)
        let first = try data.start(Sample.plan(), at: now, premium: false)
        try Sample.knock(&data, at: now)
        let second = try data.start(Sample.plan(1), at: now, premium: false)
        XCTAssertEqual(StepEntry(data: data, date: now).journeyID, second)
        try Sample.knock(&data, at: now)
        let night = StepEntry(data: data, date: now)
        XCTAssertEqual(night.journeyID, first)
        XCTAssertEqual(night.today, 2)
        XCTAssertEqual(night.garden.piles, 1)
        let next = StepEntry(data: data, date: try Sample.date(1, month: 6, hour: 0))
        XCTAssertEqual(next.journeyID, first)
        XCTAssertEqual(next.today, 0)
        XCTAssertEqual(next.garden.piles, 0)
        XCTAssertEqual(next.garden.pebbles, 0)
        let pending = try XCTUnwrap(data.current)
        try data.retire(pending)
        let retired = try XCTUnwrap(data.runs.first { $0.id == first })
        XCTAssertNil(StepLiveAttributes.snapshot(retired))
    }

    func testUnlockUsesTheStrongestReceiptRegardlessOfIterationOrder() {
        let statuses: [UnlockStatus] = [.revoked, .absent, .valid, .unverified]
        var forward = UnlockStatus.absent
        var backward = UnlockStatus.absent
        for state in statuses { forward.include(state) }
        for state in statuses.reversed() { backward.include(state) }
        XCTAssertEqual(forward, .valid)
        XCTAssertEqual(backward, .valid)
        var old = UnlockStatus.unverified
        old.include(.revoked)
        old.include(.absent)
        XCTAssertEqual(old, .revoked)
    }

    func testDemoStatesUseSelfContainedSampleDataAndRoutes() async throws {
        try await MainActor.run {
            func arguments(_ name: String) -> [String] { ["TinySteps", "-demo", name] }
            let empty = StepsStore(arguments: arguments("empty"))
            XCTAssertTrue(empty.isDemo)
            XCTAssertTrue(empty.data.runs.isEmpty)
            let home = StepsStore(arguments: arguments("home"))
            let run = try XCTUnwrap(home.data.current)
            XCTAssertEqual(home.data.active.count, 2)
            XCTAssertEqual(run.done.count, 2)
            XCTAssertEqual(run.steps.count, 4)
            XCTAssertTrue(home.path.isEmpty)
            XCTAssertNoThrow(try home.data.validate())
            let library = StepsStore(arguments: arguments("templates"))
            XCTAssertEqual(library.tab, .library)
            let garden = StepsStore(arguments: arguments("garden"))
            XCTAssertEqual(garden.tab, .garden)
            XCTAssertFalse(garden.data.garden(month: Day.month(garden.now)).items.isEmpty)
            let stats = StepsStore(arguments: arguments("stats"))
            XCTAssertEqual(stats.tab, .review)
            let steps = StepsStore(arguments: arguments("steps"))
            guard case let .editor(draft, .preview)? = steps.path.last else { return XCTFail("Missing preview") }
            XCTAssertEqual(draft.id, "desk")
            let focus = StepsStore(arguments: arguments("focus"))
            guard case let .focus(id, revision, seconds)? = focus.path.last else { return XCTFail("Missing focus") }
            XCTAssertEqual(id, focus.data.current?.id)
            XCTAssertEqual(revision, focus.data.current?.revision)
            XCTAssertEqual(seconds, 120)
            let done = StepsStore(arguments: arguments("done"))
            guard case let .done(completed)? = done.path.last else { return XCTFail("Missing completion") }
            XCTAssertTrue(done.data.runs.contains { $0.id == completed && $0.finished })
            let card = StepsStore(arguments: arguments("card"))
            guard case let .card(plan)? = card.path.last else { return XCTFail("Missing card") }
            XCTAssertEqual(plan, draft)
            let paid = StepsStore(arguments: arguments("paywall"))
            XCTAssertEqual(paid.path, [.premium])
            XCTAssertFalse(paid.pro)
            XCTAssertTrue([empty, home, library, garden, stats, steps, focus, done, card].allSatisfy {
                $0.isDemo && $0.alert == nil && !$0.path.contains(.premium)
            })
        }
    }
}
