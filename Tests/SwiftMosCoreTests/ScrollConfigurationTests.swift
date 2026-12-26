import SwiftMosCore
import XCTest

final class ScrollConfigurationTests: XCTestCase {
    func testDefaultsMatchMosBaseline() {
        let config = ScrollConfiguration()
        XCTAssertTrue(config.smooth)
        XCTAssertTrue(config.reverse)
        XCTAssertEqual(config.step, 35)
        XCTAssertEqual(config.speed, 3)
        XCTAssertEqual(config.duration, 3.9)
        XCTAssertTrue(config.precision)
        XCTAssertEqual(config.horizontalModifier, .shift)
        XCTAssertEqual(config.dashModifier, .none)
        XCTAssertEqual(config.disableModifier, .control)
    }

    func testBlacklistAppliesSelectedFeaturesOnly() {
        var config = ScrollConfiguration()
        config.rules = [AppRule(bundleIdentifier: "test.editor", name: "Editor", smooth: true, reverse: false)]

        let editor = config.behavior(for: "test.editor", flags: [])
        XCTAssertFalse(editor.smooth)
        XCTAssertTrue(editor.reverse)
        for id in ["test.other", nil] {
            let other = config.behavior(for: id, flags: [])
            XCTAssertTrue(other.smooth)
            XCTAssertTrue(other.reverse)
        }
    }

    func testWhitelistRequiresExplicitFeatureSelectionAndRespectsGlobalOff() {
        var config = ScrollConfiguration()
        config.exceptionMode = .whitelist
        config.rules = [AppRule(bundleIdentifier: "test.editor", name: "Editor", smooth: true, reverse: false)]
        let editor = config.behavior(for: "test.editor", flags: [])
        XCTAssertTrue(editor.smooth)
        XCTAssertFalse(editor.reverse)
        for id in ["test.other", nil] {
            let other = config.behavior(for: id, flags: .maskShift)
            XCTAssertFalse(other.smooth)
            XCTAssertFalse(other.reverse)
            XCTAssertFalse(other.horizontal)
        }

        config.smooth = false
        XCTAssertFalse(config.behavior(for: "test.editor", flags: []).smooth)
    }

    func testHoldToDisableLeavesReversalAndTakesPriorityOverDash() {
        var config = ScrollConfiguration()
        config.dashModifier = .option
        let accelerating = config.behavior(for: nil, flags: .maskAlternate)
        XCTAssertTrue(accelerating.smooth)
        XCTAssertTrue(accelerating.dash)
        XCTAssertFalse(accelerating.outputFlags.contains(.maskAlternate))

        let temporarilyDisabled = config.behavior(for: nil, flags: [.maskControl, .maskAlternate])
        XCTAssertFalse(temporarilyDisabled.smooth)
        XCTAssertFalse(temporarilyDisabled.dash)
        XCTAssertTrue(temporarilyDisabled.reverse)
    }

    func testPersistenceRoundTripsAcrossStoreInstances() throws {
        let suite = "com.personal.swiftmos.tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ConfigurationStore(defaults: defaults)
        XCTAssertEqual(store.load(), ScrollConfiguration())

        var config = ScrollConfiguration()
        config.step = 83
        config.speed = 4.1
        config.duration = 1.8
        config.reverse = false
        config.smooth = false
        config.precision = false
        config.horizontalModifier = .command
        config.dashModifier = .option
        config.disableModifier = .none
        config.exceptionMode = .whitelist
        config.rules = [AppRule(bundleIdentifier: "test.editor", name: "Editor", smooth: false)]
        store.save(config)

        let secondStore = ConfigurationStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(secondStore.load(), config)
    }

    func testPersistenceClampsInvalidValuesAndRecoversFromCorruption() throws {
        let suite = "com.personal.swiftmos.tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ConfigurationStore(defaults: defaults)
        var config = ScrollConfiguration()
        config.step = 300
        config.speed = .infinity
        config.duration = 0
        let rule = AppRule(bundleIdentifier: "test.editor", name: "Editor")
        config.rules = [rule, rule, AppRule(bundleIdentifier: "", name: "Unknown")]
        store.save(config)

        let loaded = store.load()
        XCTAssertEqual(loaded.step, 120)
        XCTAssertEqual(loaded.speed, 3)
        XCTAssertEqual(loaded.duration, 1)
        XCTAssertEqual(loaded.rules, [rule])

        defaults.set(Data("invalid".utf8), forKey: "scrollConfiguration")
        XCTAssertEqual(store.load(), ScrollConfiguration())
    }
}
