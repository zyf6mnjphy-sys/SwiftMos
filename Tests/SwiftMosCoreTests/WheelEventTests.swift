import CoreGraphics
@testable import SwiftMosCore
import XCTest

final class WheelEventTests: XCTestCase {
    func testContinuousAndGesturePhasesIndependentlyPreventModification() throws {
        let config = ScrollConfiguration()
        let behavior = config.behavior(for: nil, flags: .maskShift)
        let discrete = try scrollEvent()
        XCTAssertEqual(WheelEvent.classify(discrete), .discrete)

        for field: CGEventField in [.scrollWheelEventIsContinuous, .scrollWheelEventScrollPhase, .scrollWheelEventMomentumPhase] {
            let gesture = try scrollEvent()
            gesture.flags = .maskShift
            gesture.setIntegerValueField(field, value: 1)
            XCTAssertEqual(WheelEvent.classify(gesture), .continuous)

            WheelEvent.transformDiscrete(gesture, behavior: behavior)
            XCTAssertEqual(gesture.getIntegerValueField(field), 1)
            XCTAssertEqual(gesture.getIntegerValueField(.scrollWheelEventDeltaAxis1), 3)
            XCTAssertEqual(gesture.getIntegerValueField(.scrollWheelEventDeltaAxis2), 0)
            XCTAssertEqual(gesture.flags, .maskShift)
        }
    }

    func testSyntheticPixelEventsAreTaggedAndPassThrough() throws {
        let source = try XCTUnwrap(WheelEvent.makeScrollEventSource())
        let event = try XCTUnwrap(WheelEvent.pixelEvent(PixelDelta(vertical: 7, horizontal: -4),
                                                      source: source, flags: .maskCommand))
        XCTAssertEqual(WheelEvent.classify(event), .synthetic)
        XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), WheelEvent.sourceTag)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventIsContinuous), 1)
        XCTAssertEqual(event.flags, .maskCommand)

        WheelEvent.transformDiscrete(event, behavior: ScrollConfiguration().behavior(for: nil, flags: event.flags))
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), 7)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), -4)
    }

    func testSyntheticPixelEventUsesLiveCursorWithoutSuppressingInput() throws {
        let source = try XCTUnwrap(WheelEvent.makeScrollEventSource())
        XCTAssertEqual(source.localEventsSuppressionInterval, 0)

        let cursorBefore = try XCTUnwrap(CGEvent(source: nil)).location
        let event = try XCTUnwrap(WheelEvent.pixelEvent(PixelDelta(vertical: 1, horizontal: 0), source: source, flags: []))
        let location = event.location
        let cursorAfter = try XCTUnwrap(CGEvent(source: nil)).location

        XCTAssertGreaterThanOrEqual(location.x, min(cursorBefore.x, cursorAfter.x) - 1)
        XCTAssertLessThanOrEqual(location.x, max(cursorBefore.x, cursorAfter.x) + 1)
        XCTAssertGreaterThanOrEqual(location.y, min(cursorBefore.y, cursorAfter.y) - 1)
        XCTAssertLessThanOrEqual(location.y, max(cursorBefore.y, cursorAfter.y) + 1)
    }

    func testUntaggedPixelEventStillPassesAsContinuous() throws {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                         wheelCount: 2, wheel1: 7, wheel2: -4, wheel3: 0))
        event.flags = .maskShift
        XCTAssertEqual(event.getIntegerValueField(.eventSourceUserData), 0)
        XCTAssertEqual(WheelEvent.classify(event), .continuous)

        WheelEvent.transformDiscrete(event, behavior: ScrollConfiguration().behavior(for: nil, flags: event.flags))
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), 7)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), -4)
        XCTAssertEqual(event.flags, .maskShift)
    }

    func testNativeReversalPreservesMetadataAndHorizontalDirection() throws {
        let event = try scrollEvent(horizontal: -2)
        event.flags = .maskCommand
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 2.75)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 28)
        let behavior = ScrollConfiguration().behavior(for: "test.app", flags: event.flags)
        WheelEvent.transformDiscrete(event, behavior: behavior)

        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), -3)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), -2.75)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), -28)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis2), -2)
        XCTAssertEqual(event.flags, .maskCommand)
        XCTAssertEqual(WheelEvent.classify(event), .discrete)
    }

    func testShiftRemapsVerticalAfterReversalAndPreservesOtherModifiers() throws {
        let event = try scrollEvent(horizontal: -2)
        event.flags = [.maskShift, .maskCommand]
        let behavior = ScrollConfiguration().behavior(for: nil, flags: event.flags)
        WheelEvent.transformDiscrete(event, behavior: behavior)

        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis1), 0)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventDeltaAxis2), -5)
        XCTAssertEqual(event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2), -5)
        XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), -50)
        XCTAssertEqual(event.flags, .maskCommand)
    }

    func testSameWheelTravelAtDifferentSpeedsProducesSamePixels() throws {
        let config = ScrollConfiguration()
        let behavior = config.behavior(for: nil, flags: [])
        func scroll(_ values: [Double], framesBetween: Int, precision: Bool) throws -> Int {
            var motion = SmoothScrollPhysics()
            var pixels = 0
            func advance() {
                let delta = motion.advance(by: 1.0 / 120, duration: config.duration, precision: precision)
                pixels += Int(delta.vertical)
            }
            for value in values {
                // Natural scrolling reverses the sign of the physical wheel delta.
                let event = try scrollEvent()
                event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: max(1, Int64(value)))
                event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: value)
                event.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: -1)
                let ticks = WheelEvent.detents(of: event, precision: precision)
                motion.enqueue(behavior.transform(ticks), step: config.step, speed: config.speed)
                for _ in 0..<framesBetween { advance() }
            }
            for _ in 0..<240 where !motion.isSettled { advance() }
            XCTAssertTrue(motion.isSettled)
            return pixels
        }

        for precision in [true, false] {
            let slow = try scroll([0.1, 0.1, 0.1, 0.1, 0.1, 0.1], framesBetween: 90, precision: precision)
            let fast = try scroll([0.1, 0.7484, 1.621, 2.408, 3.019, 3.066], framesBetween: 2, precision: precision)
            XCTAssertEqual(slow, -630)
            XCTAssertEqual(fast, slow)
        }
    }

    func testRawWheelTravelPreservesMergedAndFractionalTicksOnBothAxes() throws {
        let event = try scrollEvent(horizontal: -3)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 7.5)
        event.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: -2)
        event.setDoubleValueField(.scrollWheelEventRawDeltaAxis2, value: 0.25)
        for precision in [true, false] {
            let travel = WheelEvent.detents(of: event, precision: precision)
            XCTAssertEqual(travel, WheelDelta(vertical: 2, horizontal: -0.25))
            let shift = ScrollConfiguration().behavior(for: nil, flags: .maskShift)
            XCTAssertEqual(shift.transform(travel), WheelDelta(vertical: 0, horizontal: -2.25))
        }
    }

    func testMissingRawDeltaFallsBackPerAxis() throws {
        let event = try scrollEvent()
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 2.75)
        event.setDoubleValueField(.scrollWheelEventRawDeltaAxis2, value: -0.5)
        XCTAssertEqual(WheelEvent.detents(of: event, precision: true), WheelDelta(vertical: 2.75, horizontal: -0.5))
        XCTAssertEqual(WheelEvent.detents(of: event, precision: false), WheelDelta(vertical: 3, horizontal: -0.5))
    }

    private func scrollEvent(horizontal: Int32 = 0) throws -> CGEvent {
        try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line,
                              wheelCount: 2, wheel1: 3, wheel2: horizontal, wheel3: 0))
    }
}
