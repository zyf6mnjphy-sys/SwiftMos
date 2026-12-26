import SwiftMosCore
import XCTest

final class SmoothScrollPhysicsTests: XCTestCase {
    func testConservesDistanceAndSettlesAtDifferentRefreshRates() {
        for refresh in [60.0, 120.0, 144.0] {
            var physics = SmoothScrollPhysics()
            physics.enqueue(WheelDelta(vertical: 1, horizontal: -0.5), step: 35, speed: 3)
            physics.enqueue(WheelDelta(vertical: 2, horizontal: -0.5), step: 35, speed: 3)

            let output = drain(&physics, at: refresh)
            XCTAssertEqual(output.reduce(0) { $0 + $1.vertical }, 315)
            XCTAssertEqual(output.reduce(0) { $0 + $1.horizontal }, -105)
            XCTAssertTrue(output.allSatisfy { $0.vertical >= 0 && $0.horizontal <= 0 })
            XCTAssertTrue(physics.advance(by: 1 / refresh, duration: 3.9, precision: true).isZero)
        }
    }

    func testDurationChangesResponseTime() {
        var fast = SmoothScrollPhysics()
        fast.enqueue(WheelDelta(vertical: 1), step: 35, speed: 3)
        var slow = fast
        let fastFirst = fast.advance(by: 1 / 60, duration: 1, precision: true)
        let slowFirst = slow.advance(by: 1 / 60, duration: 6, precision: true)

        XCTAssertGreaterThan(fastFirst.vertical, slowFirst.vertical)
        let fastTail = drain(&fast, duration: 1)
        let slowTail = drain(&slow, duration: 6)
        XCTAssertLessThan(fastTail.count, slowTail.count)
    }

    func testReversalDropsExistingInertia() {
        var physics = SmoothScrollPhysics()
        physics.enqueue(WheelDelta(vertical: 4), step: 35, speed: 3)
        XCTAssertGreaterThan(physics.advance(by: 1 / 60, duration: 3.9, precision: true).vertical, 0)
        physics.enqueue(WheelDelta(vertical: -1), step: 35, speed: 3)

        let output = drain(&physics)
        XCTAssertTrue(output.allSatisfy { $0.vertical <= 0 })
        XCTAssertEqual(output.reduce(0) { $0 + $1.vertical }, -105)
    }

    func testChangingAxisCancelsMotionOnTheOriginalAxis() {
        var physics = SmoothScrollPhysics()
        physics.enqueue(WheelDelta(vertical: 2), step: 35, speed: 3)
        _ = physics.advance(by: 1 / 60, duration: 3.9, precision: true)
        physics.enqueue(WheelDelta(vertical: 0, horizontal: 1), step: 35, speed: 3)

        let output = drain(&physics)
        XCTAssertTrue(output.allSatisfy { $0.vertical == 0 })
        XCTAssertEqual(output.reduce(0) { $0 + $1.horizontal }, 105)
    }

    func testDashDoublesDistanceAndCancelDropsBothAxes() {
        var physics = SmoothScrollPhysics()
        physics.enqueue(WheelDelta(vertical: -1, horizontal: 1), step: 35, speed: 3, dash: true)
        let output = drain(&physics)
        XCTAssertEqual(output.reduce(0) { $0 + $1.vertical }, -210)
        XCTAssertEqual(output.reduce(0) { $0 + $1.horizontal }, 210)

        physics.enqueue(WheelDelta(vertical: -1, horizontal: 1), step: 35, speed: 3)
        physics.cancel()
        XCTAssertTrue(physics.isSettled)
        XCTAssertTrue(physics.advance(by: 1 / 60, duration: 3.9, precision: true).isZero)
    }

    func testPrecisionCarriesFractionsAndCoarseModeHasNoRecoil() {
        var smooth = SmoothScrollPhysics()
        smooth.enqueue(WheelDelta(vertical: 0.625, horizontal: -0.625), step: 35, speed: 3)
        var coarse = smooth

        let preciseOutput = drain(&smooth, at: 144)
        let coarseOutput = drain(&coarse, at: 144, precision: false)
        XCTAssertTrue(preciseOutput.contains { $0.vertical == 1 })
        for output in [preciseOutput, coarseOutput] {
            XCTAssertEqual(output.reduce(0) { $0 + $1.vertical }, 66)
            XCTAssertEqual(output.reduce(0) { $0 + $1.horizontal }, -66)
            XCTAssertTrue(output.allSatisfy { $0.vertical >= 0 && $0.horizontal <= 0 })
        }
    }

    private func drain(
        _ physics: inout SmoothScrollPhysics, at refresh: Double = 60, duration: Double = 3.9, precision: Bool = true
    ) -> [PixelDelta] {
        var output: [PixelDelta] = []
        for _ in 0..<Int(2 * refresh) where !physics.isSettled {
            output.append(physics.advance(by: 1 / refresh, duration: duration, precision: precision))
        }
        XCTAssertTrue(physics.isSettled)
        return output
    }
}
