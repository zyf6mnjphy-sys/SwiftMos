import CoreGraphics
import Foundation

public enum WheelModifier: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, shift, option, control, command

    public var id: Self { self }

    public var flag: CGEventFlags {
        switch self {
        case .none: []
        case .shift: .maskShift
        case .option: .maskAlternate
        case .control: .maskControl
        case .command: .maskCommand
        }
    }

    public func isHeld(in flags: CGEventFlags) -> Bool {
        self != .none && flags.contains(flag)
    }
}

public enum ExceptionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case blacklist, whitelist

    public var id: Self { self }
}

public struct AppRule: Codable, Equatable, Identifiable, Sendable {
    public let bundleIdentifier: String
    public let name: String
    public var smooth: Bool
    public var reverse: Bool

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String, smooth: Bool = true, reverse: Bool = true) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.smooth = smooth
        self.reverse = reverse
    }
}

public struct ScrollConfiguration: Codable, Equatable, Sendable {
    public static let bundleIdentifier = "com.personal.swiftmos"
    public static let stepRange = 10...120
    public static let speedRange = 1.0...6.0
    public static let durationRange = 1.0...6.0

    public var smooth = true
    public var reverse = true
    public var step = 35
    public var speed = 3.0
    public var duration = 3.9
    public var precision = true
    public var horizontalModifier = WheelModifier.shift
    public var dashModifier = WheelModifier.none
    public var disableModifier = WheelModifier.control
    public var exceptionMode = ExceptionMode.blacklist
    public var rules: [AppRule] = []

    public init() {}

    public var needsEventTap: Bool {
        smooth || reverse || horizontalModifier != .none
    }

    public func behavior(for bundleIdentifier: String?, flags: CGEventFlags) -> WheelBehavior {
        let rule = rules.first { $0.bundleIdentifier == bundleIdentifier }
        let smoothAllowed = allows(rule?.smooth)
        let reverseAllowed = allows(rule?.reverse)
        let smoothWheel = smooth && smoothAllowed && !disableModifier.isHeld(in: flags)
        let horizontalWheel = (smoothAllowed || reverseAllowed) && horizontalModifier.isHeld(in: flags)
        let dash = smoothWheel && dashModifier.isHeld(in: flags)
        var outputFlags = flags
        if horizontalWheel { outputFlags.remove(horizontalModifier.flag) }
        if dash { outputFlags.remove(dashModifier.flag) }

        return WheelBehavior(
            smooth: smoothWheel,
            reverse: reverse && reverseAllowed,
            horizontal: horizontalWheel,
            dash: dash,
            outputFlags: outputFlags
        )
    }

    private func allows(_ selected: Bool?) -> Bool {
        switch exceptionMode {
        case .blacklist: selected != true
        case .whitelist: selected == true
        }
    }

    fileprivate func validated() -> Self {
        var value = self
        value.step = Self.stepRange.clamping(step)
        value.speed = speed.isFinite ? Self.speedRange.clamping(speed) : Self().speed
        value.duration = duration.isFinite ? Self.durationRange.clamping(duration) : Self().duration
        var identifiers = Set<String>()
        value.rules = rules.filter { !$0.bundleIdentifier.isEmpty && identifiers.insert($0.bundleIdentifier).inserted }
        return value
    }
}

public struct WheelBehavior: Equatable, Sendable {
    public let smooth: Bool
    public let reverse: Bool
    public let horizontal: Bool
    public let dash: Bool
    public let outputFlags: CGEventFlags

    public func transform(_ delta: WheelDelta) -> WheelDelta {
        let vertical = reverse ? -delta.vertical : delta.vertical
        return horizontal
            ? WheelDelta(vertical: 0, horizontal: delta.horizontal + vertical)
            : WheelDelta(vertical: vertical, horizontal: delta.horizontal)
    }
}

public struct ConfigurationStore {
    private static let key = "scrollConfiguration"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> ScrollConfiguration {
        guard let data = defaults.data(forKey: Self.key),
              let config = try? PropertyListDecoder().decode(ScrollConfiguration.self, from: data) else {
            return ScrollConfiguration()
        }
        return config.validated()
    }

    public func save(_ config: ScrollConfiguration) {
        guard let data = try? PropertyListEncoder().encode(config.validated()) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

private extension ClosedRange {
    func clamping(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
