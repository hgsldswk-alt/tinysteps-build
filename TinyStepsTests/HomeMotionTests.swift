import CoreGraphics
import Foundation
import XCTest
@testable import TinySteps

final class HomeMotionTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    func testFlightArcsTouchesBouncesAndSettlesAtSlotSize() {
        let origin = CGPoint(x: 120, y: 60)
        let slot = CGPoint(x: 40, y: 460)
        func pose(_ phase: CGFloat) -> PebblePose {
            PebblePose(from: origin, to: slot, phase: phase)
        }
        XCTAssertEqual(pose(-1).center, origin)
        XCTAssertEqual(pose(0).size, 44)
        let mid = pose(0.425)
        XCTAssertEqual(mid.center.x, 146, accuracy: 0.001)
        XCTAssertEqual(mid.center.y, 64, accuracy: 0.001)
        XCTAssertEqual(mid.degrees, 180, accuracy: 0.001)
        XCTAssertEqual(pose(0.85).center.y, slot.y, accuracy: 0.001)
        XCTAssertEqual(pose(0.925).center.x, slot.x, accuracy: 0.001)
        XCTAssertEqual(pose(0.925).center.y, slot.y - 12, accuracy: 0.001)
        XCTAssertEqual(pose(1).center, slot)
        XCTAssertEqual(pose(1.2).size, PebblePose.slotSize, accuracy: 0.001)
    }

    func testProgressWindowAlwaysReservesExactlyOneLandingSlot() {
        for total in [1, 6, 9, 10, 60] {
            for count in 1...total {
                let air = ProgressSlots(done: count, total: total, inFlight: true)
                let rest = ProgressSlots(done: count, total: total, inFlight: false)
                XCTAssertEqual(air.indices, rest.indices)
                XCTAssertEqual(air.indices.filter(air.isTarget), [count - 1])
                XCTAssertEqual(air.indices.filter(air.showsStone), air.indices.filter { $0 < count - 1 })
                XCTAssertEqual(rest.indices.filter(rest.showsStone), rest.indices.filter { $0 < count })
            }
        }
    }

    func testKnockCommitsBeforeHandoffAndLastStepHoldsTheFullRow() async throws {
        try await MainActor.run {
            let store = StepsStore(arguments: ["TinySteps", "-demo", "empty"])
            store.start(Sample.plan(2))
            let first = try XCTUnwrap(store.data.current)
            store.knock(first, reduce: false)
            let flight = try XCTUnwrap(store.flight)
            let last = try XCTUnwrap(store.data.current)
            XCTAssertEqual(last.done.count, 1)
            XCTAssertEqual(flight.done, last.done.count)
            XCTAssertEqual(flight.source.steps.first, first.steps.first)
            XCTAssertNotEqual(last.steps.first, first.steps.first)
            XCTAssertEqual(flight.phase(at: flight.start.addingTimeInterval(0.225)), 0.5, accuracy: 0.001)
            XCTAssertFalse(flight.canFinish(at: flight.start.addingTimeInterval(0.44)))
            XCTAssertTrue(flight.canFinish(at: flight.start.addingTimeInterval(0.45)))
            store.knock(last, reduce: false)
            XCTAssertEqual(store.data.current, last)
            store.land(flight)
            XCTAssertFalse(store.busy)
            XCTAssertTrue(store.path.isEmpty)

            store.knock(last, reduce: false)
            let final = try XCTUnwrap(store.flight)
            XCTAssertNil(store.data.current)
            XCTAssertTrue(store.path.isEmpty)
            let settled = final.start.addingTimeInterval(KnockFlight.duration)
            XCTAssertEqual(final.phase(at: settled), 1)
            XCTAssertFalse(final.canFinish(at: settled))
            XCTAssertTrue(final.canFinish(at: settled.addingTimeInterval(0.10)))
            store.land(flight)
            XCTAssertTrue(store.busy)
            store.land(final)
            XCTAssertFalse(store.busy)
            XCTAssertEqual(store.path, [.done(first.id)])
        }
    }

    func testReducedMotionCommitsAndNavigatesSynchronously() async throws {
        try await MainActor.run {
            let store = StepsStore(arguments: ["TinySteps", "-demo", "empty"])
            store.start(Sample.plan(2))
            let run = try XCTUnwrap(store.data.current)
            store.knock(run, reduce: true)
            XCTAssertNil(store.flight)
            let next = try XCTUnwrap(store.data.current)
            XCTAssertEqual(next.steps.first, run.steps.last)
            XCTAssertEqual(next.done.count, 1)
            store.knock(next, reduce: true)
            XCTAssertNil(store.flight)
            XCTAssertEqual(store.path, [.done(run.id)])
            XCTAssertEqual(store.data.totalSteps, 2)
        }
    }

    func testPageSlideFollowsChosenDirectionEvenWithTwoRuns() throws {
        var data = StepsData()
        try data.start(Sample.plan(), premium: true)
        let first = try XCTUnwrap(data.current)
        try data.start(Sample.plan(), premium: true)
        let other = try XCTUnwrap(data.current)
        for backward in [false, true] {
            let page = try XCTUnwrap(HomeTurn(from: first, to: other, previousPage: backward, start: start))
            XCTAssertEqual(page.kind, .page)
            let side: CGFloat = backward ? -1 : 1
            let half = page.phase(at: start.addingTimeInterval(page.duration / 2))
            XCTAssertEqual(page.pose(incoming: true, phase: 0).x, side)
            XCTAssertEqual(page.pose(incoming: false, phase: half).x, -side / 2)
            XCTAssertEqual(page.pose(incoming: true, phase: half).x, side / 2)
            XCTAssertEqual(page.pose(incoming: true, phase: 1), HomePose())
        }
    }

    func testStepIdentityDrivesSkipAndUndoRetracesCardMotion() throws {
        var data = StepsData()
        try data.start(Sample.plan(), at: start, premium: true)
        let first = try XCTUnwrap(data.current)
        var edited = first
        edited.steps[0].title = "Edited"
        edited.revision = UUID()
        XCTAssertNil(HomeTurn(from: first, to: edited, previousPage: false, start: start))
        try data.advance(id: first.id, revision: first.revision, skip: true)
        let skipped = try XCTUnwrap(data.current)
        let skip = try XCTUnwrap(HomeTurn(from: first, to: skipped, previousPage: false, start: start))
        XCTAssertEqual(skip.kind, .card)
        XCTAssertFalse(skip.backward)
        let old = skip.pose(incoming: false, phase: 0.5)
        let new = skip.pose(incoming: true, phase: 0.5)
        XCTAssertLessThan(old.x, 0)
        XCTAssertGreaterThan(new.x, 0)
        XCTAssertLessThan(new.y, old.y)
        XCTAssertLessThan(old.scale, 1)
        XCTAssertGreaterThan(new.zIndex, old.zIndex)

        try Sample.knock(&data, at: start)
        let advanced = try XCTUnwrap(data.current)
        let forward = try XCTUnwrap(HomeTurn(from: skipped, to: advanced, previousPage: false, start: start))
        try data.undo(advanced)
        let restored = try XCTUnwrap(data.current)
        let undo = try XCTUnwrap(HomeTurn(from: advanced, to: restored, previousPage: false, start: start))
        XCTAssertTrue(undo.backward)
        for t: CGFloat in [0, 0.25, 0.5, 0.75, 1] {
            XCTAssertEqual(undo.pose(incoming: true, phase: t), forward.pose(incoming: false, phase: 1 - t))
            XCTAssertEqual(undo.pose(incoming: false, phase: t), forward.pose(incoming: true, phase: 1 - t))
        }
    }
}
