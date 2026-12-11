import Foundation
import GRDB

public struct Attachment: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "attachments"

    public var id: String
    public var receiptId: String
    public var itemId: String?
    public var serviceRecordId: String?
    public var taskId: String?
    public var serviceId: String?
    public var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case receiptId = "receipt_id"
        case itemId = "item_id"
        case serviceRecordId = "service_record_id"
        case taskId = "task_id"
        case serviceId = "service_id"
        case createdAt = "created_at"
    }

    public init(
        id: String = UUID().uuidString,
        receiptId: String,
        itemId: String? = nil,
        serviceRecordId: String? = nil,
        taskId: String? = nil,
        serviceId: String? = nil,
        createdAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.receiptId = receiptId
        self.itemId = itemId
        self.serviceRecordId = serviceRecordId
        self.taskId = taskId
        self.serviceId = serviceId
        self.createdAt = createdAt
    }
}
