// SPDX-License-Identifier: GPL-2.0-or-later

import LinkLiteCore
import ServiceManagement
import XCTest
@testable import LinkLite

final class ElgatoStudioSupportTests: XCTestCase {
    @available(macOS 13.0, *)
    @MainActor
    private func state(_ status: SMAppService.Status, displayLink: Bool = false, prompter: Bool = true,
                       path: String = "/Applications/LinkLite.app") -> ElgatoStudioState {
        ElgatoStudioSupport.state(status, displayLinkInstalled: displayLink, hasPrompter: prompter, appPath: path)
    }

    @available(macOS 13.0, *)
    @MainActor
    func testStateFollowsTheLaunchAgent() {
        XCTAssertEqual(state(.enabled), .on)
        XCTAssertEqual(state(.requiresApproval), .needsApproval)
        XCTAssertEqual(state(.notRegistered), .off)
        XCTAssertEqual(state(.notFound), .off)
    }

    @available(macOS 13.0, *)
    @MainActor
    func testCannotBeTurnedOnWithoutWhatItNeeds() {
        XCTAssertEqual(state(.notRegistered, displayLink: true), .displayLinkInstalled)
        XCTAssertEqual(state(.notRegistered, prompter: false), .noPrompter)
        XCTAssertEqual(state(.notRegistered, path: "/Users/me/dist/LinkLite.app"), .outsideApplications)
        for blocked in [ElgatoStudioState.displayLinkInstalled, .noPrompter, .outsideApplications] {
            XCTAssertFalse(blocked.canChange)
        }
    }

    /// The helper keeps running when the Prompter is unplugged or the app is moved.
    @available(macOS 13.0, *)
    @MainActor
    func testCanAlwaysBeTurnedOff() {
        let on = state(.enabled, prompter: false, path: "/Users/me/LinkLite.app")
        XCTAssertEqual(on, .on)
        XCTAssertTrue(on.canChange)
    }

    func testRecognisesPromptersByVendorOrName() {
        XCTAssertTrue(ElgatoPrompter.isPrompter(vendorID: 0x2489, name: "Elgato Prom."))
        XCTAssertTrue(ElgatoPrompter.isPrompter(vendorID: 0x2489, name: "DisplayLink Monitor 1"))
        XCTAssertTrue(ElgatoPrompter.isPrompter(vendorID: 1, name: "Elgato PromXL"))
        XCTAssertTrue(ElgatoPrompter.isPrompter(vendorID: 1, name: "Prompter XL"))
        XCTAssertFalse(ElgatoPrompter.isPrompter(vendorID: 0x10ac, name: "DELL U3225QE"))
    }
}
