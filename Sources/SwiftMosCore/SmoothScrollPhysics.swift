import Foundation

public struct WheelDelta: Equatable, Sendable {
    public let vertical: Double
    public let horizontal: Double

    public init(vertical: Double, horizontal: Double = 0) {
        self.vertical = vertical
        self.horizontal = horizontal
    }

    public var isZero: Bool { vertical == 0 && horizontal == 0 }
}

public struct PixelDelta: Equatable, Sendable {
    public let vertical: Int32
    public let horizontal: Int32

    public var isZero: Bool { vertical == 0 && horizontal == 0 }
}

public struct SmoothScrollPhysics: Sendable {
    private static let settleThreshold = 0.25
    private static let dashMultiplier = 2.0
    private var vertical = Axis()
    private var horizontal = Axis()

    public init() {}

    public var isSettled: Bool { vertical.remaining == 0 && horizontal.remaining == 0 }

    public mutating func enqueue(_ detents: WheelDelta, step: Int, speed: Double, dash: Bool = false) {
        let scale = Double(step) * speed * (dash ? Self.dashMultiplier : 1)
        let verticalDistance = detents.vertical * scale
        let horizontalDistance = detents.horizontal * scale
        guard verticalDistance.isFinite, horizontalDistance.isFinite,
              verticalDistance != 0 || horizontalDistance != 0 else { return }

        let verticalOverlap = verticalDistance * vertical.remaining
        let horizontalOverlap = horizontalDistance * horizontal.remaining
        if verticalOverlap < 0 || horizontalOverlap < 0
            || (!isSettled && verticalOverlap == 0 && horizontalOverlap == 0) {
            cancel()
        }
        vertical.add(verticalDistance)
        horizontal.add(horizontalDistance)
    }

    public mutating func advance(by elapsed: TimeInterval, duration: Double, precision: Bool) -> PixelDelta {
        guard elapsed.isFinite, elapsed > 0, duration.isFinite, duration > 0 else {
            return PixelDelta(vertical: 0, horizontal: 0)
        }
        let decayRate = 1 / (0.014 * duration)
        let decay = exp(-decayRate * elapsed)
        return PixelDelta(
            vertical: vertical.advance(elapsed: elapsed, rate: decayRate, decay: decay, precision: precision),
            horizontal: horizontal.advance(elapsed: elapsed, rate: decayRate, decay: decay, precision: precision)
        )
    }

    public mutating func cancel() {
        vertical = Axis()
        horizontal = Axis()
    }

    private struct Axis: Sendable {
        var remaining = 0.0
        var velocity = 0.0
        var subpixel = 0.0

        mutating func add(_ distance: Double) {
            // Bound a stalled queue so an unusually large wheel burst cannot overflow a CGEvent.
            remaining = min(max(remaining + distance, -32_000), 32_000)
        }

        mutating func advance(elapsed: TimeInterval, rate: Double, decay: Double, precision: Bool) -> Int32 {
            guard remaining != 0 else { return 0 }

            // Evaluate the critically damped spring at the elapsed time, independent of frame rate.
            let drift = (rate * remaining - velocity) * elapsed
            let nextRemaining = (remaining + drift) * decay
            let nextVelocity = (velocity + rate * drift) * decay
            let settled = abs(nextRemaining) < settleThreshold && abs(nextVelocity) * elapsed < settleThreshold
            subpixel += settled ? remaining : remaining - nextRemaining

            // Quartz scroll points are integer pixels. Carry fractions into the next frame.
            let pixels = precision || settled ? subpixel.rounded() : (subpixel / 3).rounded(.towardZero) * 3
            if settled {
                self = Axis()
            } else {
                remaining = nextRemaining
                velocity = nextVelocity
                subpixel -= pixels
            }
            return Int32(pixels)
        }
    }
}
