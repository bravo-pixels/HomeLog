import Foundation
import GRDB

public struct System: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "systems"

    public var id: String
    public var name: String
    public var description: String?
    public var notes: String?
    /// SF Symbol name, e.g. "drop.fill" — added in schema v2, so nil for any
    /// row created before that migration ran.
    public var icon: String?
    public var homeId: String
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, description, notes, icon
        case homeId = "home_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        name: String,
        description: String? = nil,
        notes: String? = nil,
        icon: String? = nil,
        homeId: String,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.notes = notes
        self.icon = icon
        self.homeId = homeId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
