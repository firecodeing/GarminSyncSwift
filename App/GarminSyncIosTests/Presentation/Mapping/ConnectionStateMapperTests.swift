import SwiftUI
import Testing
@testable import Presentation

struct ConnectionStateMapperTests {
    @Test
    func statusLabelMatchesState() {
        #expect(ConnectionStateMapper.statusLabel(for: .connected) == String(localized: "Connected"))
        #expect(ConnectionStateMapper.statusLabel(for: .reconnecting) == String(localized: "Reconnecting…"))
        #expect(ConnectionStateMapper.statusLabel(for: .connecting) == String(localized: "Connecting…"))
        #expect(ConnectionStateMapper.statusLabel(for: .pairing) == String(localized: "Pairing…"))
        #expect(ConnectionStateMapper.statusLabel(for: .disconnected) == String(localized: "Disconnected"))
    }

    @Test
    func badgeColorMatchesState() {
        #expect(ConnectionStateMapper.badgeColor(for: .connected) == .green)
        #expect(ConnectionStateMapper.badgeColor(for: .connecting) == .orange)
        #expect(ConnectionStateMapper.badgeColor(for: .pairing) == .orange)
        #expect(ConnectionStateMapper.badgeColor(for: .reconnecting) == .orange)
        #expect(ConnectionStateMapper.badgeColor(for: .disconnected) == .gray)
    }
}
