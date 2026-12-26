import CoreGraphics

public enum WheelEventKind: Equatable, Sendable {
    case synthetic, continuous, discrete
}

public enum WheelEvent {
    public static let sourceTag: Int64 = 0x534D4F53

    public static func classify(_ event: CGEvent) -> WheelEventKind {
        if event.getIntegerValueField(.eventSourceUserData) == sourceTag { return .synthetic }
        if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            || event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0
            || event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 {
            return .continuous
        }
        return .discrete
    }

    public static func detents(of event: CGEvent, precision: Bool) -> WheelDelta {
        let raw = rawDelta.read(from: event)
        let lines = lineDelta.read(from: event)
        let fixed = fixedDelta.read(from: event)

        func ticks(raw: Double, lines: Double, fixed: Double) -> Double {
            // Quartz applies acceleration and natural scrolling to the line deltas.
            // Keep their direction, but measure travel in raw wheel units.
            guard raw.isFinite, raw != 0 else {
                // Older drivers and generated events may omit raw data on either axis.
                return precision && fixed != 0 ? fixed : lines
            }
            let direction = fixed != 0 ? fixed : lines
            return direction == 0 ? raw : Double(signOf: direction, magnitudeOf: raw)
        }

        return WheelDelta(
            vertical: ticks(raw: raw.vertical, lines: lines.vertical, fixed: fixed.vertical),
            horizontal: ticks(raw: raw.horizontal, lines: lines.horizontal, fixed: fixed.horizontal)
        )
    }

    public static func transformDiscrete(_ event: CGEvent, behavior: WheelBehavior) {
        guard classify(event) == .discrete, behavior.reverse || behavior.horizontal else { return }
        let lines = behavior.transform(lineDelta.read(from: event))
        let fixed = behavior.transform(fixedDelta.read(from: event))
        let points = behavior.transform(pointDelta.read(from: event))

        // Updating the integer line delta also updates the other representations.
        lineDelta.write(lines, to: event)
        fixedDelta.write(fixed, to: event)
        pointDelta.write(points, to: event)
        event.flags = behavior.outputFlags
    }

    public static func makeScrollEventSource() -> CGEventSource? {
        let source = CGEventSource(stateID: .privateState)
        source?.localEventsSuppressionInterval = 0
        return source
    }

    public static func pixelEvent(_ delta: PixelDelta, source: CGEventSource?, flags: CGEventFlags) -> CGEvent? {
        guard !delta.isZero,
              let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel,
                                  wheelCount: 2, wheel1: delta.vertical, wheel2: delta.horizontal, wheel3: 0) else {
            return nil
        }
        event.setIntegerValueField(.eventSourceUserData, value: sourceTag)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        // Quartz initializes each frame at the live cursor position.
        event.flags = flags
        return event
    }

    private static let rawDelta = AxisFields(vertical: .scrollWheelEventRawDeltaAxis1, horizontal: .scrollWheelEventRawDeltaAxis2)
    private static let lineDelta = AxisFields(vertical: .scrollWheelEventDeltaAxis1, horizontal: .scrollWheelEventDeltaAxis2)
    private static let fixedDelta = AxisFields(vertical: .scrollWheelEventFixedPtDeltaAxis1, horizontal: .scrollWheelEventFixedPtDeltaAxis2)
    private static let pointDelta = AxisFields(vertical: .scrollWheelEventPointDeltaAxis1, horizontal: .scrollWheelEventPointDeltaAxis2)

    private struct AxisFields {
        let vertical: CGEventField
        let horizontal: CGEventField

        func read(from event: CGEvent) -> WheelDelta {
            WheelDelta(vertical: event.getDoubleValueField(vertical), horizontal: event.getDoubleValueField(horizontal))
        }

        func write(_ delta: WheelDelta, to event: CGEvent) {
            event.setDoubleValueField(vertical, value: delta.vertical)
            event.setDoubleValueField(horizontal, value: delta.horizontal)
        }
    }
}
