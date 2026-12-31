import Dispatch
import Foundation
import XCTest
@testable import TinySteps

final class StorageTests: XCTestCase {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func fixture() throws -> StepsData {
        let day = try Sample.date(8)
        var sample = StepsData()
        let desk = try XCTUnwrap(Catalog.all.first { $0.id == "desk" })
        try sample.saveRoutine(desk, premium: false)
        sample.routines[0].reminder = 425
        try sample.saveTemplate(Sample.plan(), premium: false)
        let routineID = sample.routines[0].id
        try sample.start(desk, routineID: routineID, at: day, premium: false)
        try Sample.knock(&sample, at: day.addingTimeInterval(60))
        sample.hidden.insert("water")
        sample.reminder = 1100
        sample.haptics = false
        sample.theme = 2
        sample.gardens[Day.month(day)] = [Placement(id: "moss", x: 0.3, y: 0.7)]
        return sample
    }

    func testBackupRoundTripPreservesContentWithoutTransferringUnlock() throws {
        let state = try fixture()
        let bytes = try Transfer.backup(state)
        let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        let fields = try XCTUnwrap(object)
        XCTAssertNil(fields["pro"])
        XCTAssertNil(fields["verifiedUnlock"])
        XCTAssertEqual(try Transfer.decode(bytes), state)
        let vault = Vault(root: try directory())
        let recovered = try vault.restore(Transfer.decode(bytes), replacing: nil)
        XCTAssertNotEqual(recovered.version, state.version)
        XCTAssertNotEqual(recovered.current?.revision, state.current?.revision)
        XCTAssertEqual(recovered.current?.done, state.current?.done)
        XCTAssertEqual(recovered.current?.steps, state.current?.steps)
        XCTAssertEqual(try vault.read(), recovered)
    }

    func testRestoringCannotSilentlyUndoAnotherProcessWrite() throws {
        let app = Vault(root: try directory())
        let widget = Vault(root: app.root)
        let before = try app.update { $0 = try self.fixture() }
        let after = try widget.update { state in try Sample.knock(&state, at: Sample.date(9)) }
        XCTAssertThrowsError(try app.restore(before, replacing: before.version)) { error in
            guard case Problem.recovery = error else { return XCTFail("Expected changed data") }
        }
        XCTAssertEqual(try app.read(), after)
        let restored = try app.restore(before, replacing: after.version)
        XCTAssertEqual(restored.totalSteps, before.totalSteps)
        let old = try XCTUnwrap(before.current)
        XCTAssertThrowsError(try widget.update {
            try $0.advance(id: old.id, revision: old.revision, skip: false)
        })
        XCTAssertEqual(try app.read(), restored)
    }

    func testBrokenFileCannotBeOverwrittenByEditsOrDailySnapshots() throws {
        let root = try directory()
        let vault = Vault(root: root)
        let initial = try vault.update { $0 = try self.fixture() }
        let saved = try XCTUnwrap(vault.backups().first)
        let file = root.appendingPathComponent("steps.json")
        let broken = Data("{\"runs\":[".utf8)
        try broken.write(to: file, options: .atomic)
        XCTAssertThrowsError(try vault.read()) { error in
            guard case Problem.corrupt = error else { return XCTFail("Expected read failure") }
        }
        XCTAssertThrowsError(try vault.update { $0.theme = 0 })
        XCTAssertThrowsError(try vault.snapshot())
        XCTAssertEqual(try Data(contentsOf: file), broken)
        let backup = try vault.saved(saved)
        XCTAssertEqual(backup, initial)
        let restored = try vault.restore(backup, replacing: nil)
        XCTAssertEqual(restored.routines, initial.routines)
        XCTAssertEqual(try vault.read(), restored)
        let damaged = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "damaged" }
        let quarantined = try XCTUnwrap(damaged.first)
        XCTAssertEqual(try Data(contentsOf: quarantined), broken)
    }

    func testRejectedEditDoesNotPublishOrReplacePriorBackup() throws {
        let vault = Vault(root: try directory())
        let original = try vault.update { $0 = try self.fixture() }
        let url = try XCTUnwrap(vault.backups().first)
        XCTAssertThrowsError(try vault.update { $0.reminder = -1 })
        XCTAssertThrowsError(try vault.update { $0.runs[0].steps[0].minutes = 0 })
        XCTAssertThrowsError(try vault.update { $0.haptics = true; throw Problem.stale })
        XCTAssertEqual(try vault.read(), original)
        XCTAssertEqual(try vault.saved(url), original)
        XCTAssertThrowsError(try Vault(root: nil).read())
    }

    func testDailyBackupsRotateAtSevenDistinctDates() throws {
        let vault = Vault(root: try directory())
        let original = try vault.update { $0.reminder = 540 }
        let calendar = Day.calendar()
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2099, month: 1, day: 1, hour: 10)))
        for offset in 0..<10 {
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: start))
            try vault.snapshot(at: day)
            try vault.snapshot(at: day.addingTimeInterval(300))
        }
        let urls = try vault.backups()
        XCTAssertEqual(urls.count, 7)
        XCTAssertEqual(urls.first?.lastPathComponent, "2099-01-10.json")
        XCTAssertEqual(urls.last?.lastPathComponent, "2099-01-04.json")
        for url in urls { XCTAssertEqual(try vault.saved(url), original) }
    }

    func testConcurrentIndependentWritersPreserveEveryEdit() throws {
        let root = try directory()
        let app = Vault(root: root)
        try app.update { $0.reminder = 0 }
        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            let writer = Vault(root: root)
            do {
                try writer.update { state in
                    let prior = state.reminder ?? 0
                    state.reminder = prior + 1
                }
            } catch { XCTFail("Could not serialize write: \(error)") }
        }
        XCTAssertEqual(try app.read().reminder, 16)
    }

    func testSimultaneousAppAndWidgetTapsCanOnlyEarnOnePebble() throws {
        let root = try directory()
        let initial = try Vault(root: root).update { _ = try $0.start(Sample.plan(), premium: false) }
        let run = try XCTUnwrap(initial.current)
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            do {
                try Vault(root: root).update {
                    try $0.advance(id: run.id, revision: run.revision, skip: false)
                }
            } catch Problem.stale {
                return
            } catch { XCTFail("Unexpected error: \(error)") }
        }
        let latest = try Vault(root: root).read()
        XCTAssertEqual(latest.totalSteps, 1)
        XCTAssertEqual(latest.current?.steps.first, run.steps[1])
    }

    func testTemplateFileRoundTripAssignsNewIdentifiers() throws {
        let plan = try XCTUnwrap(Catalog.all.first)
        let file = try directory().appendingPathComponent("desk.tinysteps")
        try Transfer.template(plan).write(to: file)
        let contents = try Transfer.read(file, limit: Transfer.planLimit)
        let imported = try Transfer.importPlan(contents)
        XCTAssertNotEqual(imported.id, plan.id)
        XCTAssertEqual(imported.title, plan.title)
        XCTAssertEqual(imported.category, plan.category)
        XCTAssertEqual(imported.steps.map(\.title), plan.steps.map(\.title))
        XCTAssertEqual(imported.steps.map(\.minutes), plan.steps.map(\.minutes))
        XCTAssertTrue(Set(imported.steps.map(\.id)).isDisjoint(with: plan.steps.map(\.id)))
        var data = StepsData()
        try data.saveTemplate(imported, premium: false)
        XCTAssertEqual(data.custom, [imported])
        XCTAssertTrue(data.overrides.isEmpty)
        XCTAssertNoThrow(try data.validate())
    }

    func testTemplateImportRejectsInvalidDataBeforeUse() throws {
        struct Untrusted: Codable {
            var format: String
            var plan: Plan
        }
        let normal = Sample.plan()
        let encoder = JSONEncoder()
        let wrong = try encoder.encode(Untrusted(format: "other.1", plan: normal))
        XCTAssertThrowsError(try Transfer.importPlan(wrong))
        XCTAssertThrowsError(try Transfer.importPlan(Data("{}".utf8)))
        XCTAssertThrowsError(try Transfer.importPlan(Transfer.backup(fixture())))
        var duplicate = normal
        duplicate.steps.append(normal.steps[0])
        var blank = normal
        blank.title = "  "
        var control = normal
        control.steps[0].title = "two\nlines"
        var long = normal
        long.title = String(repeating: "a", count: 141)
        var badTime = normal
        badTime.steps[0].minutes = 181
        for plan in [duplicate, blank, control, long, badTime, Sample.plan(0), Sample.plan(61)] {
            let bytes = try encoder.encode(Untrusted(format: "tinysteps.plan.1", plan: plan))
            XCTAssertThrowsError(try Transfer.importPlan(bytes))
            XCTAssertThrowsError(try Transfer.template(plan))
        }
        let large = Data(repeating: 32, count: Transfer.planLimit + 1)
        XCTAssertThrowsError(try Transfer.importPlan(large)) { error in
            guard case Problem.oversized = error else { return XCTFail("Expected size rejection") }
        }
    }

    func testOversizedBackupIsRejectedBeforeReadingItsContents() throws {
        let file = try directory().appendingPathComponent("big.json")
        try Data().write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(Transfer.backupLimit + 1))
        try handle.close()
        XCTAssertThrowsError(try Transfer.read(file, limit: Transfer.backupLimit)) { error in
            guard case Problem.oversized = error else { return XCTFail("Expected file size rejection") }
        }
    }

    func testBackupImportRejectsInvalidStructureBeforeRestore() throws {
        let sample = try fixture()
        let mutations: [(inout StepsData) -> Void] = [
            { $0.schema = 99 },
            { $0.reminder = 1440 },
            { $0.routines[0].reminder = -1 },
            { $0.runs[0].done[0].day = "2026-02-29" },
            { $0.focusedID = UUID() },
            { $0.hidden.insert("unrecognized") },
            { $0.custom[0].id = "desk" },
            { $0.gardens["2026-05"] = [Placement(id: "moss", x: -1, y: 0.5)] },
            { $0.gardens["2026-05"] = [Placement(id: "unknown", x: 0, y: 0.5)] },
            { $0.gardens["2026-13"] = [] }
        ]
        for change in mutations {
            var invalid = sample
            change(&invalid)
            let bytes = try JSONEncoder().encode(invalid)
            XCTAssertThrowsError(try Transfer.decode(bytes))
        }
    }

    func testPrivateTemplateCodeValidatesAndNeverReusesTheOriginalID() throws {
        let original = Sample.plan()
        let text = try Transfer.code(original)
        let copy = try Transfer.fromCode("  " + text + "\n")
        XCTAssertEqual(copy.title, original.title)
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertEqual(copy.steps.map(\.title), original.steps.map(\.title))
        XCTAssertThrowsError(try Transfer.fromCode("tinysteps:1:bad!"))
        XCTAssertThrowsError(try Transfer.fromCode(String(repeating: "x", count: Transfer.planLimit * 2)))
    }

    func testDailySnapshotSurvivesDeletionAndRestoreHasASafetyCopy() throws {
        let vault = Vault(root: try directory())
        let first = try vault.update { $0 = try self.fixture() }
        let after = try vault.update { $0.custom.removeAll() }
        let url = try XCTUnwrap(vault.backups().first)
        XCTAssertEqual(try vault.saved(url), first)
        let restored = try vault.restore(first, replacing: after.version)
        let safety = try XCTUnwrap(vault.safetyCopy())
        XCTAssertEqual(try vault.saved(safety), after)
        XCTAssertEqual(restored.custom, first.custom)
        XCTAssertEqual(try vault.backups().count, 1)
    }

    func testInterruptedSafetyRestorePreservesBothVersionsAcrossRelaunch() throws {
        for interruption in [Vault.RestorePhase.staged, .installed] {
            let root = try directory()
            let vault = Vault(root: root)
            let day = try vault.update { $0 = try self.fixture() }
            let a = try vault.update { $0.reminder = 720 }
            let b = try vault.restore(day, replacing: a.version)
            let safety = try XCTUnwrap(vault.safetyCopy())
            let original = try vault.saved(safety)
            XCTAssertEqual(original, a)
            XCTAssertThrowsError(try vault.restore(original, replacing: b.version) { phase in
                if phase == interruption { throw Problem.storage }
            })
            XCTAssertEqual(try Transfer.decode(Data(contentsOf: safety)), a)

            let restarted = Vault(root: root)
            let current = try restarted.read()
            let prior = try restarted.saved(XCTUnwrap(restarted.safetyCopy()))
            if interruption == .staged {
                XCTAssertEqual(current, b)
                XCTAssertEqual(prior, a)
                _ = try restarted.update { $0.theme = 0 }
                XCTAssertEqual(try restarted.saved(safety), a)
            } else {
                XCTAssertEqual(current.reminder, a.reminder)
                XCTAssertEqual(current.current?.done, a.current?.done)
                XCTAssertEqual(prior, b)
            }
        }
    }

    func testFirstRestoreFailureAndBlockedSafetyRenameLeaveMainAndDailyCopyReadable() throws {
        let root = try directory()
        let vault = Vault(root: root)
        let day = try vault.update { $0.reminder = 540 }
        let original = try vault.update { $0.reminder = 720 }
        XCTAssertThrowsError(try vault.restore(day, replacing: original.version) { phase in
            if phase == .staged { throw Problem.storage }
        })
        XCTAssertNil(try Vault(root: root).safetyCopy())
        XCTAssertEqual(try vault.read(), original)

        let obstacle = root.appendingPathComponent("before-restore.json")
        try FileManager.default.createDirectory(at: obstacle, withIntermediateDirectories: false)
        XCTAssertThrowsError(try vault.restore(day, replacing: original.version))
        let reopened = Vault(root: root)
        XCTAssertEqual(try reopened.read().reminder, day.reminder)
        XCTAssertEqual(try reopened.saved(XCTUnwrap(reopened.backups().first)), day)
        try FileManager.default.removeItem(at: obstacle)
        try reopened.update { $0.theme = 2 }
        XCTAssertEqual(try reopened.saved(XCTUnwrap(reopened.safetyCopy())), original)
    }

    func testRestoredActivitiesFollowSelectionAndDoNotReopenAfterDismissal() throws {
        var backup = StepsData()
        let b = try backup.start(Sample.plan(2), premium: false)
        let a = try backup.start(Sample.plan(1), premium: false)
        var data = try Vault(root: directory()).restore(backup, replacing: nil)
        var waiting = Live.Pending(ids: [])
        let restored = Set(data.active.map(\.id))
        XCTAssertEqual(waiting.next(data, requested: restored, seen: [])?.id, a)
        data.focusedID = b
        XCTAssertEqual(waiting.next(data, seen: [a])?.id, b)
        XCTAssertEqual(waiting.ids, [b])
        var resumed = Live.Pending(ids: waiting.ids)
        XCTAssertEqual(resumed.next(data, seen: [a])?.id, b)
        XCTAssertNil(resumed.next(data, seen: [a, b]))
        data.focusedID = a
        XCTAssertNil(resumed.next(data, seen: []))
        data.focusedID = b
        XCTAssertNil(resumed.next(data, seen: []))
    }

    func testPendingRestoredActivityTakesOverAfterWidgetFinishesCurrentTask() throws {
        var data = StepsData()
        let b = try data.start(Sample.plan(2), premium: false)
        let a = try data.start(Sample.plan(1), premium: false)
        var waiting = Live.Pending(ids: [])
        XCTAssertNil(waiting.next(data, requested: [a, b], seen: [a]))
        try Sample.knock(&data, at: Sample.date(8))
        XCTAssertEqual(waiting.next(data, seen: [])?.id, b)
        let remaining = try XCTUnwrap(data.current)
        try data.retire(remaining)
        XCTAssertNil(waiting.next(data, seen: []))
        XCTAssertTrue(waiting.ids.isEmpty)
    }

    func testCSVQuotesCommasAndEscapesSpreadsheetFormulas() throws {
        var state = try fixture()
        state.runs[0].title = " =1+2"
        state.runs[0].done[0].step.title = "Desk, \"blue\""
        let bytes = Transfer.csv(state)
        XCTAssertTrue(bytes.starts(with: [0xEF, 0xBB, 0xBF]))
        let text = try XCTUnwrap(String(data: bytes, encoding: .utf8))
        XCTAssertTrue(text.contains("\"' =1+2\""))
        XCTAssertTrue(text.contains("\"Desk, \"\"blue\"\"\""))
        XCTAssertEqual(text.components(separatedBy: "\r\n").count, 2)
    }
}
