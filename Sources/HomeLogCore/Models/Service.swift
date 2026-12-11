import Foundation
import GRDB

public struct Service: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "services"

    public var id: String
    public var name: String
    public var description: String?
    public var contractorId: String?
    public var notes: String?
    public var systemId: String
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, description, notes
        case contractorId = "contractor_id"
        case systemId = "system_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        name: String,
        description: String? = nil,
        contractorId: String? = nil,
        notes: String? = nil,
        systemId: String,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.contractorId = contractorId
        self.notes = notes
        self.systemId = systemId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
