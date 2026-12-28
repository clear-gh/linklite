// SPDX-License-Identifier: GPL-2.0-or-later

import AppKit
import os
import ServiceManagement

private let log = Logger(subsystem: "com.ball.linklite", category: "elgato")

/// What the "Elgato Studio integration" setting shows.
enum ElgatoStudioState: Equatable {
    case off, on, needsApproval, displayLinkInstalled, outsideApplications, noPrompter

    /// Grayed out otherwise. A registered helper can always be turned off, whatever else is missing.
    var canChange: Bool { self == .off || self == .on || self == .needsApproval }

    var subtitle: String? {
        switch self {
        case .off, .on: nil
        case .needsApproval: "Approve LinkLite in Login Items"
        case .displayLinkInstalled: "Uninstall DisplayLink Manager first"
        case .outsideApplications: "Move LinkLite to Applications first"
        case .noPrompter: "No Elgato Prompter connected"
        }
    }
}

/// Runs the ElgatoBridge helper, which answers Elgato Studio in place of DisplayLink Manager.
@available(macOS 13.0, *)
@MainActor
final class ElgatoStudioSupport {
    private static let helperIdentifier = "com.displaylink.DisplayLinkUserAgent"
    /// In the helper's Info.plist, and so in no copy of the real DisplayLink Manager.
    private static let helperMarker = "LinkLiteElgatoBridge"
    /// The LinkLite version whose helper was last registered.
    private static let versionKey = "ElgatoBridgeVersion"

    private let service = SMAppService.agent(plistName: "com.ball.linklite.ElgatoBridge.plist")
    private let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ElgatoBridge.app")
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    private var displayLinkInstalled = false

    func state(hasPrompter: Bool) -> ElgatoStudioState {
        Self.state(service.status, displayLinkInstalled: displayLinkInstalled, hasPrompter: hasPrompter,
                   appPath: Bundle.main.bundlePath)
    }

    static func state(_ status: SMAppService.Status, displayLinkInstalled: Bool, hasPrompter: Bool,
                      appPath: String) -> ElgatoStudioState {
        // Both would offer the same service, and Elgato Studio could find either.
        if displayLinkInstalled { return .displayLinkInstalled }
        switch status {
        case .enabled: return .on
        case .requiresApproval: return .needsApproval
        default: break
        }
        if !hasPrompter { return .noPrompter }
        // Elgato Studio is sandboxed: it can read the helper's version only from Applications.
        return appPath.hasPrefix("/Applications/") ? .off : .outsideApplications
    }

    /// Looks for DisplayLink Manager, and makes way for it if it was installed after the setting was turned on.
    func refresh() {
        displayLinkInstalled = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: Self.helperIdentifier)
            .contains { Bundle(url: $0)?.object(forInfoDictionaryKey: Self.helperMarker) == nil }
        guard service.status == .enabled || service.status == .requiresApproval else { return }
        if displayLinkInstalled {
            log.info("DisplayLink Manager is installed: turning off Elgato Studio integration")
            do { try unregister() } catch {
                log.error("Elgato Studio integration: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            listHelper()
        }
    }

    /// After an update macOS may not launch the helper until it is registered again (see SMAppService.h),
    /// and the old one would keep running.
    func registerAgainAfterUpdate() async {
        guard service.status == .enabled, UserDefaults.standard.string(forKey: Self.versionKey) != version else { return }
        do {
            try await service.unregister()
            try register()
            log.info("Registered the Elgato Studio helper again after an update")
        } catch {
            log.error("Elgato Studio integration: \(error.localizedDescription, privacy: .public)")
        }
    }

    func toggle(hasPrompter: Bool) throws {
        switch state(hasPrompter: hasPrompter) {
        case .on: try unregister()
        case .off: try register()
        case .needsApproval: SMAppService.openSystemSettingsLoginItems()
        case .displayLinkInstalled, .outsideApplications, .noPrompter: break
        }
    }

    private func register() throws {
        try service.register()
        UserDefaults.standard.set(version, forKey: Self.versionKey)
        listHelper()
    }

    private func unregister() throws {
        try service.unregister()
        unlistHelper()
    }

    /// macOS does not list an app nested in another one until told to, and Elgato Studio looks for it there.
    private func listHelper() {
        let status = LSRegisterURL(helper as CFURL, true)
        if status != noErr { log.error("Could not list the Elgato Studio helper: \(status)") }
    }

    /// Undoes `listHelper`, so that Elgato Studio does not take DisplayLink Manager for installed. There is no
    /// public call for it. If this fails the helper stays listed, and quits at once if opened.
    private func unlistHelper() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
        process.arguments = ["-u", helper.path]
        do { try process.run() } catch {
            log.error("Could not unlist the Elgato Studio helper: \(error.localizedDescription, privacy: .public)")
        }
    }
}
