import CoreGraphics
import XCTest
@testable import TinySteps

final class StonePairMotionTests: XCTestCase {
    private let tray = CGSize(width: 400, height: 225)

    private func pose(_ phase: CGFloat) -> StonePairPose {
        StonePairPose(phase: phase, tray: tray)
    }

    func testShadowStaysOnSandAsPebbleRisesAndFalls() {
        let takeoff = pose(0.12)
        let rising = pose(0.25)
        let apex = pose(0.12 + 0.5 / 1.45)
        let falling = pose(0.70)
        for frame in [takeoff, rising, apex, falling, pose(0.91), pose(1)] {
            XCTAssertEqual(frame.groundY, 126, accuracy: 0.001)
        }
        XCTAssertEqual(takeoff.pebbleBaseY, takeoff.groundY)
        XCTAssertEqual(apex.pebbleBaseY, 111.2, accuracy: 0.001)
        XCTAssertEqual(apex.contactOpacity, 0)
        for frame in [rising, falling] {
            XCTAssertGreaterThan(frame.pebbleBaseY, apex.pebbleBaseY)
            XCTAssertLessThan(frame.pebbleBaseY, frame.groundY)
            XCTAssertGreaterThan(frame.shadowScale, apex.shadowScale)
            XCTAssertLessThan(frame.shadowScale, takeoff.shadowScale)
            XCTAssertGreaterThan(frame.shadowOpacity, apex.shadowOpacity)
            XCTAssertLessThan(frame.shadowOpacity, takeoff.shadowOpacity)
        }
    }

    func testTouchdownSpreadsShadowThenRestoresStaticPose() {
        let impact = pose(0.91)
        let rest = pose(1)
        XCTAssertEqual(impact.pebbleBaseY, impact.groundY)
        XCTAssertGreaterThan(impact.compression, 0.99)
        XCTAssertGreaterThan(impact.shadowScale, pose(0.82).shadowScale)
        XCTAssertGreaterThan(impact.shadowScale, pose(0.97).shadowScale)
        XCTAssertGreaterThan(pose(0.97).shadowScale, rest.shadowScale)
        XCTAssertEqual(rest.pebbleBaseY, rest.groundY)
        XCTAssertEqual(rest.compression, 0)
        XCTAssertEqual(rest.shadowScale, 1)
        XCTAssertEqual(rest.shadowOpacity, 0.30)
        XCTAssertEqual(rest.contactOpacity, 0.30)
        XCTAssertEqual(pose(1.1), rest)
    }
}
