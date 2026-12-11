import Foundation
import GRDB

public struct Home: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "homes"

    public var id: String
    public var name: String
    public var address: String?
    public var yearBuilt: Int?
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, address, notes
        case yearBuilt = "year_built"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        name: String,
        address: String? = nil,
        yearBuilt: Int? = nil,
        notes: String? = nil,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.yearBuilt = yearBuilt
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
