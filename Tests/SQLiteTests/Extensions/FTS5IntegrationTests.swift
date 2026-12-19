import XCTest
@testable import SQLite

// Note: these tests are only run when the FTS5 trait has been enabled.
class FTS5IntegrationTests: SQLiteTestCase {
    let email = SQLite.Expression<String>("email")
    let index = VirtualTable("index")

    private func createIndex() throws {
        try createOrSkip { db in
            try db.run(index.create(.FTS5(
                FTS5Config()
                    .column(email)
                    .tokenizer(.Unicode61()))
            ))
        }
        let emails = try db.prepareRowIterator(users).map { $0[email] }
        for userEmail in emails {
            try db.run(index.insert(email <- userEmail))
        }
    }

    private func createTrigramIndex() throws {
        try createOrSkip { db in
            try db.run(index.create(.FTS5(
                FTS5Config()
                  .column(email)
                  .tokenizer(.Trigram(caseSensitive: false)))
            ))
        }

        let emails = try db.prepareRowIterator(users).map { $0[email] }
        for userEmail in emails {
            try db.run(index.insert(email <- userEmail))
        }
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        try createUsersTable()
        try insertUsers("John", "Paul", "George", "Ringo")
    }

    func testMatch() throws {
        try createIndex()
        let matches = try db.prepareRowIterator(index.match("Paul")).map { $0[email ]}
        XCTAssertEqual(matches, ["Paul@example.com"])
    }

    func testMatchPartial() throws {
        try insertUsers("Paula")
        try createIndex()
        let matches = try db.prepareRowIterator(index.match("Pa*")).map { $0[email ]}
        XCTAssertEqual(matches, ["Paul@example.com", "Paula@example.com"])
    }

    func testTrigramIndex() throws {
        try createTrigramIndex()
        let matches = try db.prepareRowIterator(index.match("Paul")).map { $0 }
        XCTAssertEqual(1, matches.count)
    }

    func testWeightedBM25ChangesResultOrder() throws {
        let articles = VirtualTable("articles")
        let title = SQLite.Expression<String>("title")
        let body = SQLite.Expression<String>("body")
        try createOrSkip { db in
            try db.run(articles.create(.FTS5(FTS5Config().columns([title, body]))))
        }

        try db.run(articles.insert(title <- "swift swift", body <- "other"))
        try db.run(articles.insert(title <- "other", body <- "swift swift"))

        let titleFirst = try db.prepareRowIterator(articles.match("swift").order(articles.bm25(10.0, 1.0))).map { $0[title] }
        XCTAssertEqual(titleFirst, ["swift swift", "other"])

        let bodyFirst = try db.prepareRowIterator(articles.match("swift").order(articles.bm25(1.0, 10.0))).map { $0[title] }
        XCTAssertEqual(bodyFirst, ["other", "swift swift"])
    }

    private func createOrSkip(_ createIndex: (Connection) throws -> Void) throws {
        #if FTS5
        try createIndex(db)
        #else
        throw XCTSkip("FTS5 is not enabled")
        #endif
    }
}
