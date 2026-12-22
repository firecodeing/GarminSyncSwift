#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
public enum PersistenceMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        // Only the latest schema version is kept: there are no data
        // migrations (users reinstall the app fresh), so the store is
        // created directly with the latest schema and no stages exist.
        [PersistenceSchemaV4.self]
    }

    public static var stages: [MigrationStage] {
        []
    }
}
#endif
