// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import LinkLiteCore

/// The interface Elgato Studio calls on DisplayLink Manager. The selectors, the argument types and
/// the names and keys of the archived classes below are what Elgato Studio 2.1 expects.
@objc protocol DisplayLinkService {
    @objc(getDisplaysWithCompletionHandler:)
    func getDisplays(completionHandler: @escaping @Sendable (BridgeDisplays) -> Void)
    @objc(setDisplayBrightnessWithPersistentDisplayId:brightness:completionHandler:)
    func setBrightness(display: String, brightness: Double, completionHandler: @escaping (Int32) -> Void)
    @objc(setDisplayContrastWithPersistentDisplayId:contrast:completionHandler:)
    func setContrast(display: String, contrast: Double, completionHandler: @escaping (Int32) -> Void)
    @objc(setDisplayEnabledWithPersistentDisplayId:enabled:completionHandler:)
    func setEnabled(display: String, enabled: Bool, completionHandler: @escaping (Int32) -> Void)
    @objc(setDisplayFlipWithPersistentDisplayId:flip:completionHandler:)
    func setFlip(display: String, flip: Bool, completionHandler: @escaping (Int32) -> Void)
    @objc(enableNotifications)
    func enableNotifications()
}

/// A Prompter that LinkLite is showing a display on.
struct Prompter: Equatable, Sendable {
    var displayID: UInt32
    var name: String
    var usbProductID: UInt16
    var usbSerial: String
}

@objc(DisplayLinkDisplayV2)
final class BridgeDisplay: NSObject, NSSecureCoding {
    static let supportsSecureCoding = true
    let prompter: Prompter

    init(_ prompter: Prompter) {
        self.prompter = prompter
    }

    init?(coder: NSCoder) {
        guard let name = coder.decodeObject(of: NSString.self, forKey: "name"),
              let serial = coder.decodeObject(of: NSString.self, forKey: "usbSerialNumber") else { return nil }
        prompter = Prompter(displayID: UInt32(bitPattern: coder.decodeCInt(forKey: "CGID")),
                            name: name as String,
                            usbProductID: UInt16(truncatingIfNeeded: coder.decodeCInt(forKey: "usbPid")),
                            usbSerial: serial as String)
    }

    func encode(with coder: NSCoder) {
        let vendor = ElgatoPrompter.usbVendorID, product = prompter.usbProductID
        coder.encode("\(String(vendor, radix: 16))-\(String(product, radix: 16))-\(prompter.usbSerial)" as NSString,
                     forKey: "persistentDisplayId")
        coder.encodeCInt(Int32(bitPattern: prompter.displayID), forKey: "CGID")
        coder.encode(prompter.name as NSString, forKey: "name")
        // Required, but LinkLite cannot read them from the Prompter yet: these are placeholders.
        coder.encode(1.0, forKey: "brightness")
        coder.encode(0.5, forKey: "contrast")
        coder.encode(false, forKey: "isFlipped")
        coder.encode(true, forKey: "isEnabled")
        coder.encodeCInt(Int32(vendor), forKey: "usbVid")
        coder.encodeCInt(Int32(product), forKey: "usbPid")
        coder.encode(prompter.usbSerial as NSString, forKey: "usbSerialNumber")
    }
}

@objc(DisplaysWithStatusCodeV2)
final class BridgeDisplays: NSObject, NSSecureCoding {
    static let supportsSecureCoding = true
    let displays: [BridgeDisplay]

    init(_ displays: [BridgeDisplay]) {
        self.displays = displays
    }

    init?(coder: NSCoder) {
        displays = coder.decodeArrayOfObjects(ofClass: BridgeDisplay.self, forKey: "displays") ?? []
    }

    func encode(with coder: NSCoder) {
        coder.encode(displays as NSArray, forKey: "displays")
        coder.encode(BridgeService.success, forKey: "statusCode")
    }
}

/// Answers Elgato Studio with the Prompters LinkLite is driving.
final class BridgeService: NSObject, NSXPCListenerDelegate, DisplayLinkService, Sendable {
    static let success = 0
    static let notSupported: Int32 = 5

    private let findPrompters: @MainActor @Sendable () -> [Prompter]

    init(findPrompters: @escaping @MainActor @Sendable () -> [Prompter]) {
        self.findPrompters = findPrompters
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: DisplayLinkService.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    /// Looks every time: LinkLite keeps the display through a short USB reconnect, so a Prompter can come
    /// and go without any screen change to listen for.
    func getDisplays(completionHandler: @escaping @Sendable (BridgeDisplays) -> Void) {
        Task { @MainActor [findPrompters] in
            completionHandler(BridgeDisplays(findPrompters().map(BridgeDisplay.init)))
        }
    }

    // LinkLite cannot do any of these on a Prompter yet, and says so.
    func setBrightness(display: String, brightness: Double, completionHandler: @escaping (Int32) -> Void) {
        completionHandler(Self.notSupported)
    }

    func setContrast(display: String, contrast: Double, completionHandler: @escaping (Int32) -> Void) {
        completionHandler(Self.notSupported)
    }

    func setEnabled(display: String, enabled: Bool, completionHandler: @escaping (Int32) -> Void) {
        completionHandler(Self.notSupported)
    }

    func setFlip(display: String, flip: Bool, completionHandler: @escaping (Int32) -> Void) {
        completionHandler(Self.notSupported)
    }

    /// Elgato Studio polls `getDisplays`, so changes reach it without notifications.
    func enableNotifications() {}
}
