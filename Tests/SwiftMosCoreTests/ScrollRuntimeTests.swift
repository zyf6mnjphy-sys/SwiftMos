import SwiftMosCore
import XCTest

final class ScrollRuntimeTests: XCTestCase {
    func testClickRequestsOnceAndOnlyThenOffersSettings() {
        let denied = ScrollRuntime()
        XCTAssertEqual(denied.permissionAction(alreadyRequested: false), .request)
        XCTAssertEqual(denied.permissionAction(alreadyRequested: true), .settings)
    }

    func testEitherGrantSuppressesPendingRequestAndSettings() {
        for granted in [ScrollRuntime(accessibilityTrusted: true), ScrollRuntime(postEventAllowed: true)] {
            XCTAssertEqual(granted.permissionAction(alreadyRequested: false), .none)
            XCTAssertEqual(granted.permissionAction(alreadyRequested: true), .none)
        }
    }

    func testAccessibilityGrantAllowsTapEvenWhenPostEventPreflightFails() {
        let runtime = ScrollRuntime(accessibilityTrusted: true, postEventAllowed: false)
        XCTAssertTrue(runtime.hasPermission)
        XCTAssertTrue(runtime.canInstallTap)
        XCTAssertFalse(runtime.tapActive)
    }

    func testPostEventGrantAlsoAllowsTap() {
        let runtime = ScrollRuntime(accessibilityTrusted: false, postEventAllowed: true)
        XCTAssertTrue(runtime.hasPermission)
        XCTAssertTrue(runtime.canInstallTap)
    }

    func testBothDeniedDisallowTapInstallation() {
        let runtime = ScrollRuntime(accessibilityTrusted: false, postEventAllowed: false)
        XCTAssertFalse(runtime.hasPermission)
        XCTAssertFalse(runtime.canInstallTap)
        XCTAssertFalse(runtime.tapActive)
    }

    func testAnEnabledScrollTapIsActiveOnItsOwn() {
        let runtime = ScrollRuntime(accessibilityTrusted: true, scrollTapEnabled: true)
        XCTAssertTrue(runtime.tapActive)
    }

    func testRunningLegacyMosBlocksTapInstallationWithPermissionIntact() {
        let runtime = ScrollRuntime(accessibilityTrusted: true, legacyConflict: true)
        XCTAssertTrue(runtime.hasPermission)
        XCTAssertFalse(runtime.canInstallTap)
        XCTAssertFalse(runtime.tapActive)
    }
}
