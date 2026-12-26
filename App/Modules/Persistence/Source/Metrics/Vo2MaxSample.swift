import Foundation
import SQLiteData

/// One `max_met_data` record: the watch's maximum oxygen uptake estimate and
/// the sport category it belongs to (Q8). Mirrors GarminEntities
/// `FitVo2MaxSample`; the persistence enum is defined here because the
/// Persistence module does not depend on GarminEntities — the service maps
/// at insert.
@Table("vo2_max_samples")
public struct Vo2MaxSample: Equatable, Identifiable, Sendable {
    /// Sport category of the estimate, mirroring `FitMaxMetCategory`;
    /// `invalid` is filtered at parse.
    public enum Category: Int, Sendable {
        case generic = 0
        case cycling = 1
    }

    public let id: UUID
    public var timestamp: Date
    public var vo2Max: Double?
    public var category: Category?
    public var deviceID: Device.ID?

    public init(timestamp: Date, vo2Max: Double? = nil, category: Category? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.vo2Max = vo2Max
        self.category = category
        self.deviceID = deviceID
    }
}

extension Vo2MaxSample.Category: QueryBindable {}
