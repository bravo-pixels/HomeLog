import Foundation
import GRDB

public struct Contractor: Codable, Identifiable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "contractors"

    public var id: String
    /// Nullable: some contractors are companies with no individual point of
    /// contact, so `company` alone can stand as the identity.
    public var name: String?
    public var company: String?
    public var phone: String?
    public var email: String?
    public var specialty: String?
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, company, phone, email, specialty, notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(
        id: String = UUID().uuidString,
        name: String? = nil,
        company: String? = nil,
        phone: String? = nil,
        email: String? = nil,
        specialty: String? = nil,
        notes: String? = nil,
        createdAt: String = DatabaseDate.now,
        updatedAt: String = DatabaseDate.now
    ) {
        self.id = id
        self.name = name
        self.company = company
        self.phone = phone
        self.email = email
        self.specialty = specialty
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public extension Contractor {
    /// Matches the old app's `contractorDisplayName()`: falls back to the
    /// company name when there's no individual point of contact.
    var displayName: String { name ?? company ?? "Unnamed contractor" }
}
