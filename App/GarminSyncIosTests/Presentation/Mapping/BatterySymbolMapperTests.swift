import Testing
@testable import GarminSyncIos

struct BatterySymbolMapperTests {
    @Test
    func symbolMatchesLevelRanges() {
        #expect(BatterySymbolMapper.batterySymbol(for: 0) == "battery.25")
        #expect(BatterySymbolMapper.batterySymbol(for: 24) == "battery.25")
        #expect(BatterySymbolMapper.batterySymbol(for: 25) == "battery.50")
        #expect(BatterySymbolMapper.batterySymbol(for: 49) == "battery.50")
        #expect(BatterySymbolMapper.batterySymbol(for: 50) == "battery.75")
        #expect(BatterySymbolMapper.batterySymbol(for: 74) == "battery.75")
        #expect(BatterySymbolMapper.batterySymbol(for: 75) == "battery.100")
        #expect(BatterySymbolMapper.batterySymbol(for: 100) == "battery.100")
    }
}
