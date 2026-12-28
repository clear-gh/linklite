// SPDX-License-Identifier: GPL-2.0-or-later

// Lets Elgato Studio use a Prompter that LinkLite drives. Elgato Studio only talks to DisplayLink
// Manager, which it finds by bundle identifier and asks for the Prompter's display over XPC. This
// helper has that identifier and answers those questions. It never touches USB or the display.
//
// launchd runs it while "Elgato Studio integration" is on in LinkLite.

import AppKit

// Elgato Studio's "Start DisplayLink" can open the helper after the setting is turned off. Without
// launchd there is no service to offer, so do not pretend to be running.
guard ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == "com.ball.linklite.ElgatoBridge" else { exit(0) }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    let service = BridgeService { PrompterFinder.find() }
    let listener = NSXPCListener(machServiceName: "com.displaylink.XpcService.V2")
    listener.delegate = service
    listener.resume()
    withExtendedLifetime((service, listener)) { app.run() }
}
