import Foundation
import SwiftUI
import XCTest
@testable import TinySteps

enum Sample {
    static func plan(_ count: Int = 3) -> Plan {
        let steps = (0..<count).map { Step(title: "Step \($0 + 1)", minutes: $0 + 1) }
        return Plan(id: UUID().uuidString, title: "Desk", category: .house, steps: steps)
    }

    static func date(_ day: Int, month: Int = 5, hour: Int = 9,
                     in calendar: Calendar = Day.calendar()) throws -> Date {
        let parts = DateComponents(year: 2026, month: month, day: day, hour: hour)
        return try XCTUnwrap(calendar.date(from: parts))
    }

    static func knock(_ data: inout StepsData, at date: Date, zone: TimeZone = .current) throws {
        let run = try XCTUnwrap(data.current)
        try data.advance(id: run.id, revision: run.revision, skip: false, at: date, zone: zone)
    }
}

final class ModelTests: XCTestCase {
    func testKnockSkipUndoAndFinishKeepIdentityAndRejectRepeatedTaps() throws {
        let start = try Sample.date(1)
        var data = StepsData()
        let id = try data.start(Sample.plan(), at: start, premium: false)
        let original = try XCTUnwrap(data.current)
        XCTAssertEqual(original.progress, 0)
        XCTAssertThrowsError(try data.undo(original))
        try Sample.knock(&data, at: start.addingTimeInterval(15))
        let second = try XCTUnwrap(data.current)
        XCTAssertNotEqual(second.revision, original.revision)
        XCTAssertEqual(second.done.first?.step, original.steps[0])
        XCTAssertEqual(second.steps, Array(original.steps.dropFirst()))
        XCTAssertEqual(second.progress, 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertThrowsError(try data.advance(id: id, revision: original.revision, skip: false)) { error in
            guard case Problem.stale = error else { return XCTFail("Expected stale revision") }
        }
        try data.advance(id: id, revision: second.revision, skip: true)
        let skipped = try XCTUnwrap(data.current)
        XCTAssertEqual(skipped.steps, [original.steps[2], original.steps[1]])
        XCTAssertEqual(skipped.done, second.done)
        XCTAssertThrowsError(try data.undo(second))
        try data.undo(skipped)
        XCTAssertEqual(data.current?.steps, [original.steps[0], original.steps[2], original.steps[1]])
        XCTAssertEqual(data.totalSteps, 0)
        try Sample.knock(&data, at: start.addingTimeInterval(30))
        try Sample.knock(&data, at: start.addingTimeInterval(60))
        let final = try XCTUnwrap(data.current)
        XCTAssertThrowsError(try data.advance(id: id, revision: final.revision, skip: true))
        try Sample.knock(&data, at: start.addingTimeInterval(121))
        XCTAssertNil(data.current)
        let done = try XCTUnwrap(data.runs.first)
        XCTAssertTrue(done.finished)
        XCTAssertEqual(done.elapsed, 3)
        XCTAssertEqual(done.progress, 1)
        XCTAssertEqual(done.total, 3)
        XCTAssertEqual(done.done.map(\.step), [original.steps[0], original.steps[2], original.steps[1]])
        try data.undo(done)
        XCTAssertEqual(data.current?.steps, final.steps)
        XCTAssertEqual(data.focusedID, id)
        XCTAssertEqual(data.totalSteps, 2)
        XCTAssertNoThrow(try data.validate())
    }

    func testEditCanMoveDeleteRenameAndAddWithoutChangingEarnedSteps() throws {
        var data = StepsData()
        try data.start(Sample.plan(5), premium: false)
        try Sample.knock(&data, at: Date())
        let before = try XCTUnwrap(data.current)
        var draft = before.remaining
        draft.steps.move(fromOffsets: IndexSet(integer: 3), toOffset: 0)
        draft.steps.remove(at: 2)
        draft.steps[0].title = "Put the pens away"
        draft.steps[0].minutes = 7
        draft.steps.append(Step(title: "Stack books", minutes: 2))
        draft.title = "Fresh start"
        draft.category = .work
        try data.edit(before, remaining: draft)
        let after = try XCTUnwrap(data.current)
        XCTAssertEqual(after.title, draft.title)
        XCTAssertEqual(after.category, .work)
        XCTAssertEqual(after.done, before.done)
        XCTAssertEqual(after.steps, draft.steps)
        XCTAssertEqual(after.steps.first?.id, before.steps.last?.id)
        XCTAssertFalse(after.steps.contains(before.steps[1]))
        XCTAssertNotEqual(after.revision, before.revision)
        XCTAssertThrowsError(try data.edit(before, remaining: before.remaining))
        XCTAssertThrowsError(try data.edit(after, remaining: Sample.plan(60)))
        XCTAssertEqual(data.current, after)
    }

    @MainActor
    func testStaleEditorCannotShareOrSaveAnIncompletePlan() async throws {
        let store = StepsStore(arguments: ["test", "-demo", "empty"])
        var state = StepsData()
        try state.start(Sample.plan(), premium: false)
        try Sample.knock(&state, at: Date())
        let run = try XCTUnwrap(state.current)
        let mode = EditModeKind.active(run.id, run.revision)
        var draft = run.remaining
        draft.steps[1].title = "Put the pen away"
        let full = try mode.fullPlan(draft, in: state)
        XCTAssertEqual(full.steps, run.done.map(\.step) + draft.steps)
        XCTAssertEqual(try EditModeKind.preview.fullPlan(draft, in: state), draft)
        try Sample.knock(&state, at: Date())
        store.data = state
        XCTAssertThrowsError(try mode.fullPlan(draft, in: store.data))
        store.saveRoutine(draft, mode: mode)
        XCTAssertTrue(store.data.routines.isEmpty)
        store.saveTemplate(draft, mode: mode)
        XCTAssertTrue(store.data.custom.isEmpty)
        XCTAssertEqual(store.alert, Problem.stale.localizedDescription)
    }

    func testRetiringAStartedTaskPreservesOnlyEarnedPebbles() throws {
        let date = try Sample.date(12)
        var data = StepsData()
        let first = try data.start(Sample.plan(), at: date, premium: false)
        try data.start(Sample.plan(), at: date, premium: false)
        try Sample.knock(&data, at: date)
        let current = try XCTUnwrap(data.current)
        try data.retire(current)
        XCTAssertEqual(data.current?.id, first)
        XCTAssertEqual(data.totalSteps, 1)
        XCTAssertThrowsError(try data.undo(current))
        let untouched = try XCTUnwrap(data.current)
        try data.retire(untouched)
        XCTAssertNil(data.current)
        XCTAssertEqual(data.runs.count, 1)
        let report = MonthReport(data, date)
        XCTAssertEqual(report.garden.pebbles, 1)
        XCTAssertTrue(report.finished.isEmpty)
        XCTAssertNoThrow(try data.validate())
    }

    func testOpeningAnOldCardCannotReviveItPastTheFreeLimit() throws {
        var state = StepsData()
        try state.start(Sample.plan(1), premium: false)
        try Sample.knock(&state, at: Date())
        let old = try XCTUnwrap(state.runs.first)
        XCTAssertEqual(state.lastCompletion, old.id)
        try state.start(Sample.plan(), premium: false)
        try state.start(Sample.plan(), premium: false)
        XCTAssertThrowsError(try state.undo(old))
        XCTAssertEqual(state.active.count, 2)
        XCTAssertTrue(state.runs.last?.finished == true)
        XCTAssertNoThrow(try state.validate())
    }

    func testManualSplitHandlesCRLFAndFiveStepFallbackIsEditable() throws {
        let actions = QuickSplit.lines("  Find a cup  \r\n\n Fill it  \n")
        XCTAssertEqual(actions.map(\.title), ["Find a cup", "Fill it"])
        XCTAssertTrue(actions.allSatisfy { $0.minutes == 2 })
        let five = QuickSplit.five("Desk")
        XCTAssertEqual(five.count, 5)
        let draft = Plan(id: "new", title: "Desk", category: .house, steps: five)
        XCTAssertNoThrow(try draft.validate())
        XCTAssertEqual(Set(five.map(\.id)).count, 5)
    }

    func testSavingAnActiveRunAsARoutineRespectsWorkAlreadyDoneToday() throws {
        let now = try Sample.date(4)
        var state = StepsData()
        try state.start(Sample.plan(), at: now, premium: false)
        try Sample.knock(&state, at: now)
        let plan = try XCTUnwrap(state.current?.plan)
        try state.saveRoutine(plan, premium: false)
        state.routines[0].reminder = 600
        XCTAssertEqual(state.current?.routineID, state.routines[0].id)
        XCTAssertEqual(Reminders.plan(state, from: now, limit: 1).first?.date, try Sample.date(5, hour: 10))
    }

    func testRoutineAndEachRunGetIndependentCopies() throws {
        var data = StepsData()
        let source = Sample.plan()
        try data.saveRoutine(source, premium: false)
        let routine = try XCTUnwrap(data.routines.first)
        XCTAssertNotEqual(routine.plan.id, source.id)
        XCTAssertEqual(routine.plan.steps.map(\.title), source.steps.map(\.title))
        XCTAssertEqual(routine.plan.minutes, source.minutes)
        XCTAssertNotEqual(routine.plan.steps.map(\.id), source.steps.map(\.id))
        let first = try data.start(routine.plan, routineID: routine.id, premium: false)
        try Sample.knock(&data, at: Date())
        let second = try data.start(routine.plan, routineID: routine.id, premium: false)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(data.current?.routineID, routine.id)
        XCTAssertEqual(data.active.map(\.done.count), [0, 1])
        let ids = data.active.flatMap { $0.plan.steps.map(\.id) }
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(Set(ids).isDisjoint(with: routine.plan.steps.map(\.id)))
        XCTAssertEqual(data.routines.first, routine)
    }

    func testFreeCapsOnlyApplyToNewObjects() throws {
        var data = StepsData()
        for _ in 0..<2 { try data.start(Sample.plan(1), premium: false) }
        for _ in 0..<3 { try data.saveRoutine(Sample.plan(), premium: false) }
        for _ in 0..<5 { try data.saveTemplate(Sample.plan(), premium: false) }
        XCTAssertThrowsError(try data.start(Sample.plan(), premium: false))
        XCTAssertThrowsError(try data.saveRoutine(Sample.plan(), premium: false))
        XCTAssertThrowsError(try data.saveTemplate(Sample.plan(), premium: false))
        try data.start(Sample.plan(1), premium: true)
        try data.saveRoutine(Sample.plan(), premium: true)
        try data.saveTemplate(Sample.plan(), premium: true)
        XCTAssertEqual(data.active.count, 3)
        XCTAssertEqual(data.routines.count, 4)
        XCTAssertEqual(data.custom.count, 6)
        var edited = try XCTUnwrap(data.custom.first)
        edited.title = "Renamed"
        try data.saveTemplate(edited, premium: false)
        XCTAssertEqual(data.custom.count, 6)
        XCTAssertEqual(data.custom.first, edited)
        for _ in 0..<3 { try Sample.knock(&data, at: Date()) }
        XCTAssertTrue(data.active.isEmpty)
        XCTAssertEqual(data.runs.filter(\.finished).count, 3)
        XCTAssertNoThrow(try data.start(Sample.plan(), premium: false))
    }

    func testBuiltInOverridesCanBeHiddenAndDoNotUseCustomQuota() throws {
        var data = StepsData()
        var changed = try XCTUnwrap(Catalog.all.first { $0.id == "desk" })
        let original = changed
        changed.title = "Monday desk reset"
        try data.saveTemplate(changed, premium: false)
        XCTAssertEqual(data.visible.first { $0.id == changed.id }, changed)
        XCTAssertTrue(data.custom.isEmpty)
        data.hidden.insert(changed.id)
        XCTAssertFalse(data.visible.contains(changed))
        XCTAssertTrue(data.library.contains(changed))
        data.hidden.remove(changed.id)
        try data.start(changed, premium: false)
        try data.start(changed, premium: false)
        XCTAssertEqual(data.recent, [changed.id])
        data.overrides.removeAll()
        XCTAssertTrue(data.visible.contains(original))
        XCTAssertEqual(data.current?.title, changed.title)
        XCTAssertNoThrow(try data.validate())
    }

    func testBuiltInOverridesKeepOnlyEditedFieldsAcrossLanguages() throws {
        var data = StepsData()
        let original = try XCTUnwrap(Catalog.all.first { $0.id == "desk" })
        try data.saveTemplate(original, premium: false)
        XCTAssertTrue(data.overrides.isEmpty)
        var edited = original
        edited.steps[0].minutes = 7
        edited.steps[1].title = "My own instruction"
        edited.steps.swapAt(0, 1)
        edited.steps.removeLast()
        let added = Step(title: "My last step", minutes: 6)
        edited.steps.append(added)
        try data.saveTemplate(edited, premium: false)
        let restored = try Transfer.decode(Transfer.backup(data))
        let change = try XCTUnwrap(restored.overrides.first)
        for language in ["zh-Hans", "ja", "en"] {
            let base = try XCTUnwrap(Catalog.plans(language: language).first { $0.id == original.id })
            let localized = change.applying(to: base)
            XCTAssertEqual(localized.title, base.title)
            XCTAssertEqual(localized.steps.map(\.id), edited.steps.map(\.id))
            XCTAssertEqual(localized.steps[0].title, edited.steps[0].title)
            XCTAssertEqual(localized.steps[1].title, base.steps[0].title)
            XCTAssertEqual(localized.steps[1].minutes, 7)
            XCTAssertEqual(localized.steps[2], base.steps[2])
            XCTAssertEqual(localized.steps.last, added)
        }
        try data.saveTemplate(original, premium: false)
        XCTAssertTrue(data.overrides.isEmpty)
    }

    func testLegacyBuiltInEditsStillDecodeAsACompletePlan() throws {
        let original = try XCTUnwrap(Catalog.all.first)
        var legacy = original.copy()
        legacy.id = original.id
        let untouched = try JSONDecoder().decode(TemplateOverride.self, from: JSONEncoder().encode(legacy))
        let translated = try XCTUnwrap(Catalog.plans(language: "ja").first { $0.id == original.id })
        XCTAssertEqual(untouched.applying(to: translated), translated)
        legacy.title = "Custom title"
        legacy.steps[0].title = "Custom step"
        let bytes = try JSONEncoder().encode(legacy)
        let change = try JSONDecoder().decode(TemplateOverride.self, from: bytes)
        try change.validate()
        XCTAssertEqual(change.applying(to: original), legacy)
    }

    func testCatalogHasStableIDsAndLocalizedShortActionsInEveryLanguage() throws {
        let zh = Catalog.plans(language: "zh-Hans")
        let en = Catalog.plans(language: "en-US")
        let ja = Catalog.plans(language: "ja-JP")
        XCTAssertEqual(Category.allCases.count, 7)
        XCTAssertGreaterThanOrEqual(zh.count, 80)
        XCTAssertEqual(Set(zh.map(\.id)).count, zh.count)
        XCTAssertEqual(zh.map(\.id), en.map(\.id))
        XCTAssertEqual(zh.map(\.id), ja.map(\.id))
        XCTAssertEqual(zh.map(\.category), en.map(\.category))
        XCTAssertEqual(zh.map(\.category), ja.map(\.category))
        for group in Category.allCases {
            XCTAssertGreaterThanOrEqual(zh.filter { $0.category == group }.count, 12)
        }
        for (cn, pair) in zip(zh, zip(en, ja)) {
            let (us, jp) = pair
            for plan in [cn, us, jp] {
                try plan.validate()
                XCTAssertTrue((3...8).contains(plan.steps.count), plan.id)
                XCTAssertTrue(plan.steps.allSatisfy { (1...5).contains($0.minutes) }, plan.id)
            }
            XCTAssertEqual(cn.steps.map(\.minutes), us.steps.map(\.minutes))
            XCTAssertEqual(cn.steps.map(\.minutes), jp.steps.map(\.minutes))
            XCTAssertEqual(cn.steps.map(\.id), us.steps.map(\.id))
            XCTAssertEqual(cn.steps.map(\.id), jp.steps.map(\.id))
            let chinese = [cn.title] + cn.steps.map(\.title)
            let english = [us.title] + us.steps.map(\.title)
            let japanese = [jp.title] + jp.steps.map(\.title)
            for (a, texts) in zip(chinese, zip(english, japanese)) {
                let (b, c) = texts
                XCTAssertEqual(Set([a, b, c]).count, 3, cn.id)
                XCTAssertTrue(a.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }, a)
                XCTAssertTrue(b.utf8.contains { (65...90).contains($0) || (97...122).contains($0) }, b)
                XCTAssertTrue(c.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }, c)
            }
        }
    }
}
