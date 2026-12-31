import Foundation
import XCTest
@testable import TinySteps

final class FocusWriteRaceTests: XCTestCase {
    private func clients() throws -> (Vault, Vault) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return (Vault(root: root), Vault(root: root))
    }

    private func seed(_ vault: Vault, done: Int) throws -> Journey {
        let desk = try XCTUnwrap(Catalog.plans(language: "zh-Hans").first { $0.id == "desk" })
        XCTAssertEqual(desk.steps.count, 6)
        let date = try Sample.date(8)
        let data = try vault.update { state in
            state.haptics = true
            try state.start(desk, at: date, premium: false)
            try state.start(desk, at: date, premium: false)
            for i in 0..<done { try Sample.knock(&state, at: date.addingTimeInterval(Double(i + 1))) }
        }
        return try XCTUnwrap(data.current)
    }

    private func reject(_ client: Vault, id: UUID, revision: UUID, keeping winner: StepsData) throws {
        for skip in [false, true] {
            XCTAssertThrowsError(try client.update { try $0.advance(id: id, revision: revision, skip: skip) }) { error in
                guard case Problem.stale = error else { return XCTFail("Unexpected error: \(error)") }
            }
            XCTAssertEqual(try client.read(), winner)
        }
    }

    func testHostFirstRejectsCapturedWidgetAndActivityEvenAfterUndoReturnsSameStep() throws {
        let (app, surface) = try clients()
        let focused = try seed(app, done: 2)
        let entry = StepEntry(data: try surface.read(), date: try Sample.date(8), preview: true)
        let widgetID = try XCTUnwrap(entry.journeyID)
        let widget = try XCTUnwrap(entry.step)
        let live = try XCTUnwrap(StepLiveAttributes.snapshot(focused))
        XCTAssertEqual(widget, live)
        XCTAssertEqual(widgetID, focused.id)
        let won = try app.update { try $0.advance(id: focused.id, revision: focused.revision, skip: false) }
        XCTAssertEqual(won.totalSteps, 3)
        XCTAssertEqual(won.current?.steps.first, focused.steps.dropFirst().first)
        try reject(surface, id: widgetID, revision: widget.revision, keeping: won)
        let advanced = try XCTUnwrap(won.current)
        let undone = try app.update { try $0.undo(advanced) }
        XCTAssertEqual(undone.current?.steps.first, focused.steps.first)
        XCTAssertNotEqual(undone.current?.revision, live.revision)
        XCTAssertEqual(undone.totalSteps, 2)
        try reject(surface, id: focused.id, revision: live.revision, keeping: undone)
        XCTAssertFalse(FocusNotice.shouldSignal(id: focused.id, revision: live.revision, in: surface))
    }

    func testSurfaceFirstRejectsOldFocusButtonsAndSilencesExpiryBeforeViewReload() throws {
        for skip in [false, true] {
            let (app, surface) = try clients()
            let focused = try seed(app, done: 2)
            let cached = try app.read()
            let sibling = try XCTUnwrap(cached.active.first { $0.id != focused.id })
            XCTAssertEqual(sibling.title, focused.title)
            let live = try XCTUnwrap(StepLiveAttributes.snapshot(focused))
            let start = ContinuousClock().now
            var timer = FocusCountdown(seconds: 120, at: start)
            XCTAssertTrue(FocusNotice.shouldSignal(id: focused.id, revision: focused.revision, in: app))
            let won = try surface.update { try $0.advance(id: focused.id, revision: live.revision, skip: skip) }
            XCTAssertEqual(won.totalSteps, skip ? 2 : 3)
            XCTAssertEqual(won.current?.steps.first, focused.steps.dropFirst().first)
            XCTAssertEqual(won.active.first { $0.id == sibling.id }, sibling)
            XCTAssertTrue(timer.update(at: start.advanced(by: .seconds(120))))
            XCTAssertTrue(FocusNotice.isCurrent(FocusNotice.identifier(focused.id, focused.revision), in: cached))
            XCTAssertFalse(FocusNotice.shouldSignal(id: focused.id, revision: focused.revision, in: app))
            XCTAssertFalse(timer.update(at: start.advanced(by: .seconds(121))))
            try reject(app, id: focused.id, revision: focused.revision, keeping: won)
            let next = try XCTUnwrap(won.current)
            XCTAssertTrue(FocusNotice.shouldSignal(id: next.id, revision: next.revision, in: app))
        }
    }

    func testLastStepWonByWidgetCannotAdvanceSameNamedFallbackJourney() throws {
        let (app, surface) = try clients()
        let focused = try seed(app, done: 5)
        let snapshot = try surface.read()
        let other = try XCTUnwrap(snapshot.active.first { $0.id != focused.id })
        let entry = StepEntry(data: snapshot, date: try Sample.date(8), preview: true)
        let id = try XCTUnwrap(entry.journeyID)
        let token = try XCTUnwrap(entry.step?.revision)
        let won = try surface.update { try $0.advance(id: id, revision: token, skip: false) }
        XCTAssertEqual(won.current, other)
        XCTAssertEqual(won.lastCompletion, focused.id)
        XCTAssertEqual(won.totalSteps, 6)
        XCTAssertFalse(FocusNotice.shouldSignal(id: focused.id, revision: focused.revision, in: app))
        try reject(app, id: focused.id, revision: focused.revision, keeping: won)
        XCTAssertEqual(try app.read().current, other)
    }
}
