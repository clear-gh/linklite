// SPDX-License-Identifier: GPL-2.0-or-later

/// How the Elgato Prompters identify themselves.
public enum ElgatoPrompter {
    public static let usbVendorID: UInt16 = 0x17e9
    /// The Prompter (1024x600) and the Prompter XL (1920x1080).
    public static let usbProductIDs: [UInt16] = [0xff1a, 0xff20]

    /// Whether a display that LinkLite drives is a Prompter's. The Prompter's EDID has vendor 0x2489 and the
    /// name "Elgato Prom.". The XL's has not been seen, so any one of these is enough.
    public static func isPrompter(vendorID: UInt32, name: String) -> Bool {
        vendorID == 0x2489 || name.hasPrefix("Elgato") || name.contains("Prompter")
    }
}
