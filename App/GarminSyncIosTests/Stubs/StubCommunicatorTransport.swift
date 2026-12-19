import Foundation
import GarminCore

final class StubCommunicatorTransport: CommunicatorTransport {
    var writtenData: [[UInt8]] = []
    var notificationCharacteristics: [UUID] = []

    func write(_ data: [UInt8]) {
        writtenData.append(data)
    }

    func enableNotifications(for characteristic: UUID) {
        notificationCharacteristics.append(characteristic)
    }
}
