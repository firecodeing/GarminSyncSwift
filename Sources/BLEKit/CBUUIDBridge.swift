#if canImport(CoreBluetooth)
import CoreBluetooth

enum CBUUIDBridge {
    static func uuid(_ cbUUID: CBUUID) -> UUID {
        UUID(uuidString: cbUUID.uuidString) ?? UUID()
    }

    static func cbUUID(_ uuid: UUID) -> CBUUID {
        CBUUID(nsuuid: uuid)
    }
}
#endif
