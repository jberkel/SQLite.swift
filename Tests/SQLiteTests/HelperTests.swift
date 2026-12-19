import XCTest
@testable import SQLite

class HelperTests: XCTestCase {

    func testQuote() {
        let tests = [
            "": "\"\"",
            "foo": "\"foo\"",
            "foo\"bar": "\"foo\"\"bar\"",
            "foo\"\"bar": "\"foo\"\"\"\"bar\"",
            "foo\u{600}\"bar": "\"foo\u{600}\"\"bar\"",
            "foo\"\u{301}bar": "\"foo\"\"\u{301}bar\""
        ]

        for (string, expected) in tests {
            XCTAssertEqual(expected, string.quote())
        }
    }

}
