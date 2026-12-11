import Foundation
import GRDB

public struct Receipt: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "receipts"

    public var id: String
    public var filename: String
    public var originalName: String
    public var mimeType: String
    public var size: Int
    public var serviceRecordId: String?
    public var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, filename, size
        case originalName = "original_name"
        case mimeType = "mime_type"
        case serviceRecordId = "service_record_id"
        case createdAt = "created_at"
    }

    public init(
        id: String = UUID().uuidString,
        filename: String,
        originalName: String,
        mimeType: String,
        size: Int,
        serviceRecordId: String? = nil,
        createdAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.filename = filename
        self.originalName = originalName
        self.mimeType = mimeType
        self.size = size
        self.serviceRecordId = serviceRecordId
        self.createdAt = createdAt
    }
}
