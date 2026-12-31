import Foundation
import XCTest
@testable import TinySteps

final class SplitRecoveryTests: XCTestCase {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    private typealias Split = (before: Journey, receipt: StepSplit.Receipt)

    private func splitPair(in vault: Vault) throws -> (Split, Split) {
        let plan = Sample.plan()
        func startAndSplit(day: Int) throws -> Split {
            let start = try Sample.date(day)
            let initial = try vault.update { data in
                try data.start(plan, at: start, premium: false)
                try Sample.knock(&data, at: start.addingTimeInterval(60))
            }
            let before = try XCTUnwrap(initial.current)
            let draft = try XCTUnwrap(StepSplit(before))
            var receipt: StepSplit.Receipt?
            try vault.update { receipt = try $0.split(draft, text: "Open\nRead") }
            return (before, try XCTUnwrap(receipt))
        }
        let first = try startAndSplit(day: 1)
        return (first, try startAndSplit(day: 2))
    }

    private func assertStale(_ vault: Vault, file: StaticString = #filePath, line: UInt = #line,
                             _ change: (inout StepsData) throws -> Void) throws {
        let before = try vault.read()
        XCTAssertThrowsError(try vault.update(change), file: file, line: line) { error in
            guard case Problem.stale = error else { return XCTFail("Unexpected error: \(error)", file: file, line: line) }
        }
        XCTAssertEqual(try vault.read(), before, file: file, line: line)
    }

    func testSameNamedJourneysOnlyAcceptTheirOwnSplitReceiptsAfterReload() throws {
        let root = try directory()
        let (first, second) = try splitPair(in: Vault(root: root))
        let reopened = Vault(root: root)
        let both = try reopened.read()
        XCTAssertEqual(both.current?.id, second.before.id)
        XCTAssertEqual(both.active.count, 2)
        XCTAssertEqual(first.before.title, second.before.title)
        XCTAssertNotEqual(first.before.id, second.before.id)
        XCTAssertTrue(Set(first.receipt.inserted.map(\.id)).isDisjoint(with: second.receipt.inserted.map(\.id)))
        for split in [first, second] {
            let run = try XCTUnwrap(both.runs.first { $0.id == split.before.id })
            XCTAssertTrue(split.receipt.matches(run))
            XCTAssertEqual(run.steps, split.receipt.inserted + Array(split.before.steps.dropFirst()))
            XCTAssertEqual(run.done, split.before.done)
        }

        try assertStale(reopened) { try $0.undoSplit(first.receipt) }
        try reopened.update { $0.focusedID = first.before.id }
        try assertStale(reopened) { try $0.undoSplit(second.receipt) }
        let one = try reopened.update { try $0.undoSplit(first.receipt) }
        XCTAssertEqual(one.current?.plan, first.before.plan)
        XCTAssertEqual(one.current?.done, first.before.done)
        XCTAssertEqual(one.runs.first { $0.id == second.before.id }, both.current)

        try reopened.update { $0.focusedID = second.before.id }
        try reopened.update { try $0.undoSplit(second.receipt) }
        let final = try Vault(root: root).read()
        XCTAssertEqual(final.current?.plan, second.before.plan)
        XCTAssertEqual(final.current?.done, second.before.done)
        XCTAssertEqual(final.runs.first { $0.id == first.before.id }, one.current)
        XCTAssertEqual(final.totalSteps, 2)
    }

    func testSnapshotRestoreInvalidatesActionsAndReceiptsForBothSplitJourneys() throws {
        let root = try directory()
        let vault = Vault(root: root)
        let (first, second) = try splitPair(in: vault)
        let both = try vault.read()
        let existing = Set(try vault.backups().map(\.lastPathComponent))
        let calendar = Day.calendar()
        let now = Date()
        let candidates = (1...6).compactMap { calendar.date(byAdding: .day, value: -$0, to: now) }
        let day = try XCTUnwrap(candidates.first { !existing.contains(Day.key($0) + ".json") })
        try vault.snapshot(at: day)
        let url = try XCTUnwrap(vault.backups().first { $0.lastPathComponent == Day.key(day) + ".json" })
        let later = try vault.update { try Sample.knock(&$0, at: Sample.date(3)) }
        let advanced = try XCTUnwrap(later.current)
        XCTAssertEqual(advanced.done.last?.step, second.receipt.inserted.first)
        XCTAssertEqual(later.totalSteps, 3)
        let snapshot = try vault.saved(url)
        XCTAssertEqual(snapshot, both)
        let installed = try vault.restore(snapshot, replacing: later.version)

        let reopened = Vault(root: root)
        let restored = try reopened.read()
        XCTAssertEqual(restored, installed)
        XCTAssertNotEqual(restored.version, snapshot.version)
        XCTAssertNotEqual(restored.version, later.version)
        XCTAssertEqual(restored.focusedID, second.before.id)
        XCTAssertEqual(restored.totalSteps, 2)
        let safety = try XCTUnwrap(reopened.safetyCopy())
        XCTAssertEqual(try reopened.saved(safety), later)
        XCTAssertNotEqual(restored.current?.revision, advanced.revision)
        try assertStale(reopened) { try $0.advance(id: advanced.id, revision: advanced.revision, skip: true) }

        for split in [second, first] {
            let id = split.before.id
            let old = try XCTUnwrap(snapshot.runs.first { $0.id == id })
            let run = try XCTUnwrap(restored.runs.first { $0.id == id })
            XCTAssertEqual(run.steps, old.steps)
            XCTAssertEqual(run.done, old.done)
            XCTAssertNotEqual(run.revision, old.revision)
            XCTAssertTrue(split.receipt.matches(old))
            XCTAssertFalse(split.receipt.matches(run))

            if try reopened.read().focusedID != id { try reopened.update { $0.focusedID = id } }
            XCTAssertEqual(try reopened.read().current, run)
            try assertStale(reopened) { try $0.undoSplit(split.receipt) }
            try assertStale(reopened) { try $0.advance(id: id, revision: old.revision, skip: false) }
            let draft = try XCTUnwrap(StepSplit(old))
            try assertStale(reopened) { _ = try $0.split(draft, text: "Old\ndraft") }
        }
        let next = try reopened.update { try Sample.knock(&$0, at: Sample.date(4)) }
        XCTAssertEqual(next.current?.done.last?.step, first.receipt.inserted.first)
        XCTAssertEqual(next.totalSteps, 3)
        XCTAssertEqual(try reopened.saved(url), snapshot)
    }

    @MainActor
    func testColdStoreKeepsSplitStepsWithoutRecreatingTheUndoReceipt() async throws {
        let root = try directory()
        let session = StepsStore(arguments: ["-demo", "empty"])
        session.start(Sample.plan())
        let run = try XCTUnwrap(session.data.current)
        session.beginSplit(run)
        session.applySplit(try XCTUnwrap(StepSplit(run)), text: "Open\nRead")
        let receipt = try XCTUnwrap(session.lastSplit)
        let saved = try Vault(root: root).update { $0 = session.data }

        let reopened = StepsStore(arguments: ["-demo", "empty"])
        reopened.data = try Vault(root: root).read()
        XCTAssertTrue(receipt.matches(try XCTUnwrap(reopened.data.current)))
        XCTAssertNil(reopened.lastSplit)
        reopened.undoSplit(receipt)
        XCTAssertEqual(reopened.data, saved)
    }
}
