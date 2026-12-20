/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import Testing

@Suite("Generated mocks")
struct GeneratedMocksTests {
    @Test
    func serviceWriterMockRecordsWritesAndClose() {
        let mock = ServiceWriterMock()
        mock.write([0x01, 0x02])
        mock.close()

        #expect(mock.writeValueUInt8VoidCallsCount == 1)
        #expect(mock.writeValueUInt8VoidReceivedValue == [0x01, 0x02])
        #expect(mock.closeVoidCallsCount == 1)
        #expect(mock.closeVoidCalled)
    }
}
