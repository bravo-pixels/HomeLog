import Foundation
import Testing
import GRDB
@testable import HomeLogCore

@Suite struct UserFacingErrorTests {
    @Test func databaseErrorDropsTheSQLStatement() throws {
        let database = try AppDatabase(path: ":memory:")
        let error = try #require(throws: DatabaseError.self) {
            try database.dbQueue.write { db in
                try db.execute(sql: "INSERT INTO systems (id, name, home_id) VALUES ('s1', 'HVAC', 'missing-home')")
            }
        }

        let text = userFacingDescription(of: error)
        #expect(text == "FOREIGN KEY constraint failed")
        #expect(!text.contains("INSERT"))
    }

    @Test func otherErrorsUseLocalizedDescription() {
        let error = CocoaError(.fileNoSuchFile)
        #expect(userFacingDescription(of: error) == error.localizedDescription)
    }
}
