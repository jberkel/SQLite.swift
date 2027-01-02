import XCTest
import SQLite

// https://github.com/stephencelis/SQLite.swift/issues/1071
#if !(os(Linux) || os(Android))

class CustomFunctionNoArgsTests: SQLiteTestCase {
    typealias FunctionNoOptional              = () -> SQLite.Expression<String>
    typealias FunctionResultOptional          = () -> SQLite.Expression<String?>

    func testFunctionNoOptional() throws {
        let _: FunctionNoOptional = try db.createFunction("test", deterministic: true) {
            "a"
        }
        let result = try db.prepare("SELECT test()").scalar() as! String
        XCTAssertEqual("a", result)
    }

    func testFunctionResultOptional() throws {
        let _: FunctionResultOptional = try db.createFunction("test", deterministic: true) {
            "a"
        }
        let result = try db.prepare("SELECT test()").scalar() as! String?
        XCTAssertEqual("a", result)
    }
}

class CustomFunctionWithOneArgTests: SQLiteTestCase {
    typealias FunctionNoOptional              = (SQLite.Expression<String>) -> SQLite.Expression<String>
    typealias FunctionLeftOptional            = (SQLite.Expression<String?>) -> SQLite.Expression<String>
    typealias FunctionResultOptional          = (SQLite.Expression<String>) -> SQLite.Expression<String?>
    typealias FunctionLeftResultOptional      = (SQLite.Expression<String?>) -> SQLite.Expression<String?>

    func testFunctionNoOptional() throws {
        let _: FunctionNoOptional = try db.createFunction("test", deterministic: true) { a in
            "b" + a
        }
        let result = try db.prepare("SELECT test(?)").scalar("a") as! String
        XCTAssertEqual("ba", result)
    }

    func testFunctionLeftOptional() throws {
        let _: FunctionLeftOptional = try db.createFunction("test", deterministic: true) { a in
            "b" + a!
        }
        let result = try db.prepare("SELECT test(?)").scalar("a") as! String
        XCTAssertEqual("ba", result)
    }

    func testFunctionResultOptional() throws {
        let _: FunctionResultOptional = try db.createFunction("test", deterministic: true) { a in
            "b" + a
        }
        let result = try db.prepare("SELECT test(?)").scalar("a") as! String
        XCTAssertEqual("ba", result)
    }

    func testFunctionLeftResultOptional() throws {
        let _: FunctionLeftResultOptional = try db.createFunction("test", deterministic: true) { (a: String?) -> String? in
            "b" + a!
        }
        let result = try db.prepare("SELECT test(?)").scalar("a") as! String
        XCTAssertEqual("ba", result)
    }
}

class CustomFunctionWithTwoArgsTests: SQLiteTestCase {
    typealias FunctionNoOptional              = (SQLite.Expression<String>, SQLite.Expression<String>) -> SQLite.Expression<String>
    typealias FunctionLeftOptional            = (SQLite.Expression<String?>, SQLite.Expression<String>) -> SQLite.Expression<String>
    typealias FunctionRightOptional           = (SQLite.Expression<String>, SQLite.Expression<String?>) -> SQLite.Expression<String>
    typealias FunctionResultOptional          = (SQLite.Expression<String>, SQLite.Expression<String>) -> SQLite.Expression<String?>
    typealias FunctionLeftRightOptional       = (SQLite.Expression<String?>, SQLite.Expression<String?>) -> SQLite.Expression<String>
    typealias FunctionLeftResultOptional      = (SQLite.Expression<String?>, SQLite.Expression<String>) -> SQLite.Expression<String?>
    typealias FunctionRightResultOptional     = (SQLite.Expression<String>, SQLite.Expression<String?>) -> SQLite.Expression<String?>
    typealias FunctionLeftRightResultOptional = (SQLite.Expression<String?>, SQLite.Expression<String?>) -> SQLite.Expression<String?>

    func testNoOptional() throws {
        let _: FunctionNoOptional = try db.createFunction("test", deterministic: true) { a, b in
            a + b
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String
        XCTAssertEqual("ab", result)
    }

    func testLeftOptional() throws {
        let _: FunctionLeftOptional = try db.createFunction("test", deterministic: true) { a, b in
            a! + b
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String
        XCTAssertEqual("ab", result)
    }

    func testRightOptional() throws {
        let _: FunctionRightOptional = try db.createFunction("test", deterministic: true) { a, b in
            a + b!
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String
        XCTAssertEqual("ab", result)
    }

    func testResultOptional() throws {
        let _: FunctionResultOptional = try db.createFunction("test", deterministic: true) { a, b in
            a + b
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String?
        XCTAssertEqual("ab", result)
    }

    func testFunctionLeftRightOptional() throws {
        let _: FunctionLeftRightOptional = try db.createFunction("test", deterministic: true) { a, b in
            a! + b!
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String
        XCTAssertEqual("ab", result)
    }

    func testFunctionLeftResultOptional() throws {
        let _: FunctionLeftResultOptional = try db.createFunction("test", deterministic: true) { a, b in
            a! + b
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String?
        XCTAssertEqual("ab", result)
    }

    func testFunctionRightResultOptional() throws {
        let _: FunctionRightResultOptional = try db.createFunction("test", deterministic: true) { a, b in
            a + b!
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String?
        XCTAssertEqual("ab", result)
    }

    func testFunctionLeftRightResultOptional() throws {
        let _: FunctionLeftRightResultOptional = try db.createFunction("test", deterministic: true) { a, b in
            a! + b!
        }
        let result = try db.prepare("SELECT test(?, ?)").scalar("a", "b") as! String?
        XCTAssertEqual("ab", result)
    }
}

class CustomFunctionWithMoreArgsTests: SQLiteTestCase {
    func testThreeAndFourArgumentsKeepTheirOrder() throws {
        typealias Integer = SQLite.Expression<Int>
        let three: (Integer, Integer, Integer) -> Integer = try db.createFunction("digits", deterministic: true) { a, b, c in
            100 * a + 10 * b + c
        }
        let four: (Integer, Integer, Integer, Integer) -> Integer = try db.createFunction("digits") { a, b, c, d in
            1000 * a + 100 * b + 10 * c + d
        }

        let first = three(Integer(value: 1), Integer(value: 2), Integer(value: 3))
        let second = four(Integer(value: 4), Integer(value: 5), Integer(value: 6), Integer(value: 7))
        XCTAssertEqual(try db.scalar("SELECT \(first.template)", first.bindings) as? Int64, 123)
        XCTAssertEqual(try db.scalar("SELECT \(second.template)", second.bindings) as? Int64, 4567)
    }

    func testOptionalResultsWithMixedArgumentTypes() throws {
        let three = try db.createFunction("format3") { (prefix: String, number: Int, suffix: String) -> String? in
            number > 0 ? "\(prefix)\(number)\(suffix)" : nil
        }
        let four = try db.createFunction("format4") { (prefix: String, number: Int, suffix: String, enabled: Bool) -> String? in
            enabled ? "\(prefix)\(number)\(suffix)" : nil
        }

        let first: SQLite.Expression<String?> = three(.init(value: "["), .init(value: 2), .init(value: "]"))
        let second: SQLite.Expression<String?> = four(.init(value: "("), .init(value: 3), .init(value: ")"), .init(value: true))
        XCTAssertEqual(try db.scalar("SELECT \(first.template)", first.bindings) as? String, "[2]")
        XCTAssertNil(try db.scalar("SELECT format3('[', 0, ']')"))
        XCTAssertEqual(try db.scalar("SELECT \(second.template)", second.bindings) as? String, "(3)")
        XCTAssertNil(try db.scalar("SELECT format4('(', 3, ')', 0)"))
    }
}

class CustomFunctionTruncation: SQLiteTestCase {
    // https://github.com/stephencelis/SQLite.swift/issues/468
    func testStringTruncation() throws {
        _ = try db.createFunction("customLower") { (value: String) in value.lowercased() }
        let result = try db.prepare("SELECT customLower(?)").scalar("TÖL-AA 12") as? String
        XCTAssertEqual("töl-aa 12", result)
    }
}

class CustomFunctionBlobResultTests: SQLiteTestCase {
    // https://github.com/jberkel/SQLite.swift/issues/1220
    func testBlobResult() throws {
        _ = try db.createFunction("customData") { (value: String) in Data(value.utf8) }
        let result = try db.prepare("SELECT customData(?)").scalar("hello world") as? Blob
        XCTAssertEqual(Blob(bytes: Array("hello world".utf8)), result)
    }
}

#endif
