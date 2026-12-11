import Foundation
import GRDB

/// Named `MaintenanceTask` rather than `Task` to avoid colliding with Swift's
/// own concurrency `Task` type. Maps to the `tasks` table.
public struct MaintenanceTask: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "tasks"

    public var id: String
    public var title: String
    public var description: String?
    public var dueDate: String?
    public var repeatInterval: String?
    public var repeatAnchor: String?
    public var repeatEnd: String?
    public var status: String
    public var cost: Double?
    public var contractorId: String?
    public var systemId: String
    public var itemId: String?
    public var serviceId: String?
    public var reminderSent: Bool
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, description, status, cost
        case dueDate = "due_date"
        case repeatInterval = "repeat_interval"
        case repeatAnchor = "repeat_anchor"
        case repeatEnd = "repeat_end"
        case contractorId = "contractor_id"
        case systemId = "system_id"
        case itemId = "item_id"
        case serviceId = "service_id"
        case reminderSent = "reminder_sent"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        description: String? = nil,
        dueDate: String? = nil,
        repeatInterval: String? = nil,
        repeatAnchor: String? = nil,
        repeatEnd: String? = nil,
        status: String = "upcoming",
        cost: Double? = nil,
        contractorId: String? = nil,
        systemId: String,
        itemId: String? = nil,
        serviceId: String? = nil,
        reminderSent: Bool = false,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.dueDate = dueDate
        self.repeatInterval = repeatInterval
        self.repeatAnchor = repeatAnchor
        self.repeatEnd = repeatEnd
        self.status = status
        self.cost = cost
        self.contractorId = contractorId
        self.systemId = systemId
        self.itemId = itemId
        self.serviceId = serviceId
        self.reminderSent = reminderSent
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
