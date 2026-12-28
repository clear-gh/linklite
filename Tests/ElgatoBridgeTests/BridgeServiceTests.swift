// SPDX-License-Identifier: GPL-2.0-or-later

import XCTest
@testable import ElgatoBridge

final class BridgeServiceTests: XCTestCase {
    private let prompter = Prompter(displayID: 6, name: "Elgato Prom.", usbProductID: 0xff1a, usbSerial: "A123")

    /// Elgato Studio decodes by these class names and keys.
    func testArchiveUsesTheNamesElgatoStudioDecodes() throws {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.outputFormat = .xml
        archiver.encode(BridgeDisplays([BridgeDisplay(prompter)]), forKey: NSKeyedArchiveRootObjectKey)
        let plist = try PropertyListSerialization.propertyList(from: archiver.encodedData, format: nil)
        let objects = try XCTUnwrap((plist as? [String: Any])?["$objects"] as? [Any])
        let dictionaries = objects.compactMap { $0 as? [String: Any] }

        let classes = dictionaries.compactMap { $0["$classname"] as? String }
        XCTAssertTrue(classes.contains("DisplayLinkDisplayV2"))
        XCTAssertTrue(classes.contains("DisplaysWithStatusCodeV2"))

        let list = try XCTUnwrap(dictionaries.first { $0["displays"] != nil })
        XCTAssertEqual(list["statusCode"] as? Int, 0)
        let display = try XCTUnwrap(dictionaries.first { $0["CGID"] != nil })
        XCTAssertEqual(Set(display.keys).subtracting(["$class"]), [
            "persistentDisplayId", "CGID", "name", "brightness", "contrast", "isFlipped", "isEnabled",
            "usbVid", "usbPid", "usbSerialNumber"
        ])
        XCTAssertEqual(display["CGID"] as? Int, 6)
        XCTAssertEqual(display["usbVid"] as? Int, 0x17e9)
        XCTAssertEqual(display["usbPid"] as? Int, 0xff1a)
        XCTAssertTrue(objects.contains { $0 as? String == "17e9-ff1a-A123" })
    }

    func testReportsTheModelThatIsConnected() throws {
        var xl = prompter
        xl.usbProductID = 0xff20
        let data = try NSKeyedArchiver.archivedData(withRootObject: BridgeDisplay(xl), requiringSecureCoding: true)
        XCTAssertEqual(try NSKeyedUnarchiver.unarchivedObject(ofClass: BridgeDisplay.self, from: data)?.prompter, xl)
    }

    func testAnswersOverXPC() throws {
        let service = BridgeService { [prompter] in [prompter] }
        let listener = NSXPCListener.anonymous()
        listener.delegate = service
        listener.resume()
        defer { listener.invalidate() }

        let interface = NSXPCInterface(with: DisplayLinkService.self)
        let classes = NSSet(array: [NSArray.self, BridgeDisplay.self, BridgeDisplays.self]) as! Set<AnyHashable>
        interface.setClasses(classes, for: #selector(DisplayLinkService.getDisplays(completionHandler:)),
                             argumentIndex: 0, ofReply: true)
        let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
        connection.remoteObjectInterface = interface
        connection.resume()
        defer { connection.invalidate() }

        let answered = expectation(description: "every call is answered")
        answered.expectedFulfillmentCount = 5
        let proxy = try XCTUnwrap(connection.remoteObjectProxyWithErrorHandler { XCTFail("\($0)") } as? DisplayLinkService)
        proxy.enableNotifications()
        proxy.getDisplays { [prompter] reply in
            XCTAssertEqual(reply.displays.map(\.prompter), [prompter])
            answered.fulfill()
        }
        let refused: (Int32) -> Void = { status in
            XCTAssertEqual(status, BridgeService.notSupported)
            answered.fulfill()
        }
        proxy.setBrightness(display: "", brightness: 0.5, completionHandler: refused)
        proxy.setContrast(display: "", contrast: 0.5, completionHandler: refused)
        proxy.setEnabled(display: "", enabled: false, completionHandler: refused)
        proxy.setFlip(display: "", flip: true, completionHandler: refused)
        wait(for: [answered], timeout: 5)
    }

    /// A Prompter back from a short USB reconnect is reported again, though its display never changed.
    @MainActor
    func testLooksForPromptersOnEveryCall() async {
        @MainActor final class Bus { var connected: [Prompter] = [] }
        let bus = Bus()
        let service = BridgeService { bus.connected }
        func reported() async -> Int {
            await withCheckedContinuation { reply in service.getDisplays { reply.resume(returning: $0.displays.count) } }
        }
        let before = await reported()
        bus.connected = [prompter]
        let after = await reported()
        XCTAssertEqual([before, after], [0, 1])
    }
}
