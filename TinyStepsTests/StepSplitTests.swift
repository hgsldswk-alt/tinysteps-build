import Foundation
import XCTest
@testable import TinySteps

final class StepSplitTests: XCTestCase {
    private func seeded(_ count: Int = 4) throws -> StepsData {
        var data = StepsData()
        let plan = Sample.plan(count)
        let routine = Routine(plan: plan, reminder: 480)
        data.routines = [routine]
        data.custom = [plan]
        data.reminder = 1130
        try data.start(plan, routineID: routine.id, at: Sample.date(1), premium: false)
        return data
    }

    private func target(_ data: StepsData) throws -> StepSplit {
        try XCTUnwrap(data.current.flatMap { StepSplit($0) })
    }

    private func stale(_ body: () throws -> Void, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            guard case Problem.stale = error else { return XCTFail("Unexpected error: \(error)", file: file, line: line) }
        }
    }

    func testSplittingOnlyCurrentStepPreservesHistoryAndReminderSources() throws {
        var data = try seeded()
        try Sample.knock(&data, at: Sample.date(2))
        let before = data
        let original = try XCTUnwrap(data.current)
        let focus = FocusNotice.identifier(original.id, original.revision)
        XCTAssertTrue(FocusNotice.isCurrent(focus, in: data))
        let draft = try target(data)
        let receipt = try data.split(draft, text: "  Open notes\r\n\n 写下日期 \n 題名を書く  ")
        let current = try XCTUnwrap(data.current)
        XCTAssertEqual(receipt.inserted.map(\.title), ["Open notes", "写下日期", "題名を書く"])
        XCTAssertEqual(receipt.inserted.map(\.minutes), [1, 1, 1])
        XCTAssertEqual(current.steps, receipt.inserted + Array(original.steps.dropFirst()))
        XCTAssertEqual(current.done, original.done)
        XCTAssertEqual(current.started, original.started)
        XCTAssertEqual(current.routineID, original.routineID)
        XCTAssertEqual(data.totalSteps, before.totalSteps)
        XCTAssertEqual(data.lastCompletion, before.lastCompletion)
        XCTAssertEqual(data.routines, before.routines)
        XCTAssertEqual(data.reminder, before.reminder)
        XCTAssertEqual(data.custom, before.custom)
        XCTAssertEqual(data.recent, before.recent)
        XCTAssertFalse(FocusNotice.isCurrent(focus, in: data))
        XCTAssertEqual(try Transfer.decode(Transfer.backup(data)), data)
        let snapshot = data
        stale { _ = try data.split(draft, text: "again\nagain") }
        stale { try data.advance(id: original.id, revision: original.revision, skip: false) }
        XCTAssertEqual(data, snapshot)
    }

    func testMinuteAllocationMatchesPreviewWithRemainderAtEnd() throws {
        var run = try XCTUnwrap(seeded(1).current)
        for minutes in 1...180 {
            run.steps[0].minutes = minutes
            let draft = try XCTUnwrap(StepSplit(run))
            for count in 2...8 {
                let text = Array(repeating: "same", count: count).joined(separator: "\n")
                guard case let .ready(parts) = draft.preview(text) else { return XCTFail("Valid range") }
                let lengths = parts.map(\.minutes)
                XCTAssertEqual(lengths.count, count)
                XCTAssertEqual(lengths.reduce(0, +), max(minutes, count))
                XCTAssertEqual(lengths, lengths.sorted())
                XCTAssertGreaterThanOrEqual(lengths[0], 1)
                XCTAssertLessThanOrEqual(lengths[count - 1] - lengths[0], 1)
            }
        }
    }

    func testInvalidInputNeverTruncatesOrChangesTheRun() throws {
        var data = try seeded()
        let before = data
        let draft = try target(data)
        let long = String(repeating: "界", count: 141)
        let bytes = String(repeating: "👩🏽‍🎨", count: 100)
        for text in ["", "\n \n\t", "one\r\n", "A\n\(long)", "A\n\(bytes)", "X\nA\tB",
                     Array(repeating: "row", count: 9).joined(separator: "\n")] {
            XCTAssertThrowsError(try data.split(draft, text: text))
            XCTAssertEqual(data, before)
        }
        let line = String(repeating: "字", count: 140)
        let receipt = try data.split(draft, text: line + "\u{2028}" + line)
        XCTAssertEqual(Set(receipt.inserted.map(\.id)).count, 2)
        XCTAssertFalse(receipt.inserted.contains { $0.id == draft.original.id })
    }

    func testCapacityCountsCompletedStepsAndAllowsExactlySixty() throws {
        var data = try seeded(59)
        for _ in 0..<58 { try Sample.knock(&data, at: Sample.date(3)) }
        let draft = try target(data)
        XCTAssertEqual(draft.capacity, 2)
        XCTAssertEqual(draft.preview("A\nB\nC"), .tooMany)
        XCTAssertThrowsError(try data.split(draft, text: "A\nB\nC"))
        let receipt = try data.split(draft, text: "A\nB")
        XCTAssertEqual(receipt.inserted.map(\.minutes), [29, 30])
        XCTAssertEqual(data.current?.total, 60)
        let blocked = try target(data)
        XCTAssertEqual(blocked.capacity, 1)
        XCTAssertThrowsError(try data.split(blocked, text: "C\nD"))
        try data.validate()
    }

    func testUndoSplitRestoresExactStepWithoutUndoingPriorKnock() throws {
        var data = try seeded()
        try Sample.knock(&data, at: Sample.date(2))
        let before = try XCTUnwrap(data.current)
        let draft = try target(data)
        let receipt = try data.split(draft, text: "Open\nRead")
        try data.undoSplit(receipt)
        let restored = try XCTUnwrap(data.current)
        XCTAssertEqual(restored.plan, before.plan)
        XCTAssertEqual(restored.done, before.done)
        XCTAssertNotEqual(restored.revision, before.revision)
        XCTAssertNotEqual(restored.revision, receipt.revision)
        stale { try data.undoSplit(receipt) }
        stale { _ = try data.split(draft, text: "old\ndraft") }
        try data.undo(restored)
        XCTAssertEqual(data.current?.steps.first, before.done.last?.step)
    }

    func testNestedSplitAndEachSubsequentActionInvalidateOriginalUndo() throws {
        var data = try seeded()
        let draft = try target(data)
        let receipt = try data.split(draft, text: "A\nB")
        let run = try XCTUnwrap(data.current)
        for skip in [true, false] {
            var changed = data
            try changed.advance(id: run.id, revision: run.revision, skip: skip)
            let after = changed
            stale { try changed.undoSplit(receipt) }
            XCTAssertEqual(changed, after)
        }
        let next = try target(data)
        let second = try data.split(next, text: "A1\nA2")
        stale { try data.undoSplit(receipt) }
        try data.undoSplit(second)
        XCTAssertEqual(data.current?.steps, run.steps)
        stale { try data.undoSplit(receipt) }
    }

    func testSwitchOrSameRevisionDifferentStepCannotReceiveDraft() throws {
        var data = try seeded()
        let draft = try target(data)
        data.runs[0].steps[0].id = UUID()
        stale { _ = try data.split(draft, text: "A\nB") }
        let next = try target(data)
        try data.start(Sample.plan(), at: Sample.date(2), premium: false)
        let before = data
        stale { _ = try data.split(next, text: "A\nB") }
        XCTAssertEqual(data, before)
    }

    func testTwoVaultClientsRejectWidgetRaceAndUndoAfterRestore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        let app = Vault(root: root), widget = Vault(root: root)
        let initial = try seeded()
        let draft = try target(app.update { $0 = initial })
        let latest = try widget.update { try Sample.knock(&$0, at: Sample.date(2)) }
        stale { _ = try app.update { _ = try $0.split(draft, text: "Old\ndraft") } }
        XCTAssertEqual(try widget.read(), latest)
        var receipt: StepSplit.Receipt?
        let current = try target(latest)
        let split = try app.update { receipt = try $0.split(current, text: "New\ndraft") }
        let saved = try XCTUnwrap(receipt)
        XCTAssertEqual(try widget.read(), split)
        let restored = try app.restore(split, replacing: split.version)
        stale { _ = try app.update { try $0.undoSplit(saved) } }
        XCTAssertEqual(try widget.read(), restored)
    }

    func testRacingKnockAndSplitOnlyCommitOneRevision() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        let initial = try seeded()
        let draft = try target(Vault(root: root).update { $0 = initial })
        let results = try await withThrowingTaskGroup(of: Bool.self) { group in
            for split in [true, false] {
                group.addTask {
                    do {
                        try Vault(root: root).update { data in
                            if split { _ = try data.split(draft, text: "A\nB") }
                            else { try data.advance(id: draft.journeyID, revision: draft.revision, skip: false) }
                        }
                        return true
                    } catch Problem.stale { return false }
                }
            }
            var wins = 0
            for try await success in group { if success { wins += 1 } }
            return wins
        }
        XCTAssertEqual(results, 1)
        let saved = try XCTUnwrap(Vault(root: root).read().current)
        XCTAssertNotEqual(saved.revision, draft.revision)
        if saved.done.isEmpty {
            XCTAssertEqual(saved.steps.prefix(2).map(\.title), ["A", "B"])
            XCTAssertEqual(saved.total, 5)
        } else {
            XCTAssertEqual(saved.done.map(\.step), [draft.original])
            XCTAssertEqual(saved.total, 4)
        }
    }

    @MainActor
    func testIndependentReceiptsSurviveSwitchesButNotProgress() async throws {
        let store = StepsStore(arguments: ["-demo", "empty"])
        store.data = try seeded()
        let first = try target(store.data)
        store.beginSplit(try XCTUnwrap(store.data.current))
        store.applySplit(first, text: "A\nB")
        let firstUndo = try XCTUnwrap(store.lastSplit)
        store.start(Sample.plan(2))
        let other = try target(store.data)
        store.beginSplit(try XCTUnwrap(store.data.current))
        store.applySplit(other, text: "C\nD")
        let secondUndo = try XCTUnwrap(store.lastSplit)
        store.choose(first.journeyID)
        XCTAssertEqual(store.lastSplit?.revision, firstUndo.revision)
        store.undoSplit(secondUndo)
        XCTAssertEqual(store.data.current?.steps.first?.title, "A")
        store.skip(try XCTUnwrap(store.data.current))
        XCTAssertNil(store.lastSplit)
        store.choose(other.journeyID)
        XCTAssertEqual(store.lastSplit?.revision, secondUndo.revision)
        store.undoSplit(secondUndo)
        XCTAssertEqual(store.data.current?.steps.first, other.original)
    }

    @MainActor
    func testProtectedDraftAndInMemoryReceiptFollowOnlyCurrentRevision() async throws {
        let store = StepsStore(arguments: ["-demo", "empty"])
        store.data = try seeded()
        let initial = store.data
        let draft = try target(initial)
        store.beginSplit(try XCTUnwrap(initial.current))
        let url = try XCTUnwrap(URL(string: "tinysteps://now"))
        XCTAssertTrue(IncomingLink(url: url, notification: true).needsConfirmation(in: store.path))
        store.home()
        store.applySplit(draft, text: "Stale\ntext")
        XCTAssertNil(store.lastSplit)
        XCTAssertEqual(store.data, initial)
        store.beginSplit(try XCTUnwrap(initial.current))
        store.applySplit(draft, text: "A\nB")
        XCTAssertTrue(store.path.isEmpty)
        let receipt = try XCTUnwrap(store.lastSplit)
        XCTAssertTrue(receipt.matches(try XCTUnwrap(store.data.current)))
        store.undoSplit(receipt)
        XCTAssertNil(store.lastSplit)
        XCTAssertEqual(store.data.current?.steps, initial.current?.steps)
    }
}
