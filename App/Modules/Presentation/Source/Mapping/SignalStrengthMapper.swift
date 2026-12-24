/// Maps a Bluetooth RSSI value to the status pill tint of a scanned
/// device. The tint carries the Field Instrument palette colors through
/// `StatusPill.Tint`, so the badge stays readable in both appearances.
enum SignalStrengthMapper {
    static func pillTint(for rssi: Int) -> StatusPill.Tint {
        if rssi >= -60 { return .green }
        if rssi >= -75 { return .orange }
        return .red
    }
}
