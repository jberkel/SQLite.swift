import XCTest
@testable import SQLite

class SelectTests: SQLiteTestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        try createUsersTable()
        try createUsersDataTable()
    }

    func createUsersDataTable() throws {
        try db.execute("""
            CREATE TABLE users_name (
                id INTEGER,
                user_id INTEGER REFERENCES users(id),
                name TEXT
            )
            """
        )
    }

    func test_select_columns_from_multiple_tables() throws {
        let usersData = Table("users_name")
        let users = Table("users")

        let name = SQLite.Expression<String>("name")
        let id = SQLite.Expression<Int64>("id")
        let userID = SQLite.Expression<Int64>("user_id")
        let email = SQLite.Expression<String>("email")

        try insertUser("Joey")
        try db.run(usersData.insert(
            id <- 1,
            userID <- 1,
            name <- "Joey"
        ))

        let values: [(String, String)] = try db.prepareRowIterator(users.select(name, email).join(usersData, on: userID == users[id])).map {
            ($0[name], $0[email])
        }
        XCTAssertEqual(values.first?.0, "Joey")
        XCTAssertEqual(values.first?.1, "Joey@example.com")
    }
}
