// SPDX-License-Identifier: GPL-2.0-or-later

import AppKit
import IOKit
import LinkLiteCore

@MainActor
enum PrompterFinder {
    /// The Prompter that has both a display and a USB device. LinkLite drives one device at a time;
    /// with two connected, the model and serial may be the other one's.
    static func find() -> [Prompter] {
        let screens = NSScreen.screens.compactMap { screen -> (id: CGDirectDisplayID, name: String)? in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let id = (screen.deviceDescription[key] as? NSNumber)?.uint32Value,
                  ElgatoPrompter.isPrompter(vendorID: CGDisplayVendorNumber(id), name: screen.localizedName)
            else { return nil }
            return (id, screen.localizedName)
        }
        guard !screens.isEmpty else { return [] }
        let devices = ElgatoPrompter.usbProductIDs.flatMap { product in usbSerials(product).map { (product, $0) } }
        return zip(screens, devices).map { screen, device in
            Prompter(displayID: screen.id, name: screen.name, usbProductID: device.0, usbSerial: device.1)
        }
    }

    private static func usbSerials(_ product: UInt16) -> [String] {
        let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
        matching["idVendor"] = Int(ElgatoPrompter.usbVendorID)
        matching["idProduct"] = Int(product)
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var serials: [String] = []
        while case let device = IOIteratorNext(iterator), device != 0 {
            defer { IOObjectRelease(device) }
            let serial = IORegistryEntryCreateCFProperty(device, "USB Serial Number" as CFString, nil, 0)
            serials.append(serial?.takeRetainedValue() as? String ?? "")
        }
        return serials
    }
}
