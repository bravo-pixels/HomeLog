import Foundation
import GRDB

public struct Item: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "items"

    public var id: String
    public var name: String
    public var make: String?
    public var model: String?
    public var serialNumber: String?
    public var installDate: String?
    public var notes: String?
    public var cost: Double?
    public var systemId: String
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, make, model, notes, cost
        case serialNumber = "serial_number"
        case installDate = "install_date"
        case systemId = "system_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        name: String,
        make: String? = nil,
        model: String? = nil,
        serialNumber: String? = nil,
        installDate: String? = nil,
        notes: String? = nil,
        cost: Double? = nil,
        systemId: String,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.name = name
        self.make = make
        self.model = model
        self.serialNumber = serialNumber
        self.installDate = installDate
        self.notes = notes
        self.cost = cost
        self.systemId = systemId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
