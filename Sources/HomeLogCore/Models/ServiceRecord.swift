import Foundation
import GRDB

public struct ServiceRecord: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "service_records"

    public var id: String
    public var title: String
    public var description: String?
    public var datePerformed: String
    public var cost: Double?
    public var contractorId: String?
    public var itemId: String?
    public var systemId: String?
    public var serviceId: String?
    public var nextDueDate: String?
    public var repeatInterval: String?
    /// Free-text like the JS source's `record_type` column (default "service");
    /// kept as a raw string rather than an enum since the exact value set is
    /// defined by the UI layer, not the schema.
    public var recordType: String
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, description, cost
        case datePerformed = "date_performed"
        case contractorId = "contractor_id"
        case itemId = "item_id"
        case systemId = "system_id"
        case serviceId = "service_id"
        case nextDueDate = "next_due_date"
        case repeatInterval = "repeat_interval"
        case recordType = "record_type"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        description: String? = nil,
        datePerformed: String,
        cost: Double? = nil,
        contractorId: String? = nil,
        itemId: String? = nil,
        systemId: String? = nil,
        serviceId: String? = nil,
        nextDueDate: String? = nil,
        repeatInterval: String? = nil,
        recordType: String = "service",
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.datePerformed = datePerformed
        self.cost = cost
        self.contractorId = contractorId
        self.itemId = itemId
        self.systemId = systemId
        self.serviceId = serviceId
        self.nextDueDate = nextDueDate
        self.repeatInterval = repeatInterval
        self.recordType = recordType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
