/// Maps a body-battery level to its SF Symbol name. Shared by the dashboard,
/// the body-battery detail and the device settings screens.
enum BatterySymbolMapper {
    static func batterySymbol(for level: Int) -> String {
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }
}
