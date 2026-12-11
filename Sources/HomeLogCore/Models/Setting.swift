import GRDB

public struct Setting: Codable, Equatable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "settings"

    public var key: String
    public var value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}
