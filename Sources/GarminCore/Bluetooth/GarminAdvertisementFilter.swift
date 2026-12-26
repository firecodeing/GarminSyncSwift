import Foundation

/// Pure, CoreBluetooth-free filter deciding whether a BLE advertisement comes
/// from a Garmin device.
///
/// Garmin watches do not include the GFDI service UUID in their advertisement
/// packets, so discovery cannot filter on advertised services. Like
/// Gadgetbridge, identification therefore relies on the manufacturer specific
/// data company identifier (Garmin International Inc, 0x0087) with a
/// device-name fallback.
///
/// Operates only on raw advertisement bytes and names — never on a
/// `CBPeripheral` — so it stays unit testable without CoreBluetooth.
enum GarminAdvertisementFilter {
    /// Bluetooth company identifier of Garmin International Inc. Manufacturer
    /// specific data begins with this identifier as a 2-byte little-endian
    /// value (0x87 0x00 on the wire).
    static let garminCompanyIdentifier: UInt16 = 0x0087

    /// Distinctive product-line tokens of Garmin watch broadcast names, matched
    /// case- and diacritic-insensitively against the advertised local name.
    /// "garmin" itself is included because some firmware builds prefix it.
    private static let knownWatchNameTokens: [String] = [
        "garmin",
        "fenix", "forerunner", "vivoactive", "instinct", "tactix", "epix",
        "venu", "quatix", "vivosmart", "vivosport", "descent", "lily", "marq",
        "edge", "approach", "index", "d2 charlie", "d2 mach",
    ]

    /// Whether the advertisement belongs to a Garmin device: manufacturer data
    /// carrying the Garmin company identifier, or a known Garmin watch name.
    static func isGarminAdvertisement(manufacturerData: [UInt8]?, localName: String?) -> Bool {
        hasGarminCompanyIdentifier(manufacturerData) || hasGarminWatchName(localName)
    }

    /// Whether the manufacturer data starts with the Garmin company identifier.
    ///
    /// The Bluetooth specification stores the identifier little-endian
    /// (0x87 0x00); the big-endian order (0x00 0x87) is also accepted
    /// defensively — read little-endian it maps to the unassigned company
    /// identifier 0x8700, so the false-match risk is negligible.
    static func hasGarminCompanyIdentifier(_ manufacturerData: [UInt8]?) -> Bool {
        guard let data = manufacturerData, data.count >= 2 else { return false }
        let littleEndian = data[0] == 0x87 && data[1] == 0x00
        let bigEndian = data[0] == 0x00 && data[1] == 0x87
        return littleEndian || bigEndian
    }

    /// Company identifier parsed from the manufacturer data (first two bytes,
    /// little-endian), for diagnostics. Nil when the data is missing or too
    /// short to contain an identifier.
    static func companyIdentifier(manufacturerData: [UInt8]?) -> UInt16? {
        guard let data = manufacturerData, data.count >= 2 else { return nil }
        return UInt16(data[0]) | UInt16(data[1]) << 8
    }

    private static func hasGarminWatchName(_ localName: String?) -> Bool {
        guard let localName else { return false }
        let folded = localName.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        return knownWatchNameTokens.contains { folded.contains($0) }
    }
}
