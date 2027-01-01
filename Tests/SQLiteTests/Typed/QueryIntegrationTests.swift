import XCTest
#if SQLCipher
import SQLCipher
#elseif SQLiteSwiftCSQLite
import SQLiteSwiftCSQLite
#else
import SQLite3 // SystemSQLite
#endif
@testable import SQLite

class QueryIntegrationTests: SQLiteTestCase {

    let id = SQLite.Expression<Int64>("id")
    let email = SQLite.Expression<String>("email")
    let age = SQLite.Expression<Int>("age")

    override func setUpWithError() throws {
        try super.setUpWithError()
        try createUsersTable()
    }

    // MARK: -

    func test_select() throws {
        let managerId = SQLite.Expression<Int64>("manager_id")
        let managers = users.alias("managers")

        let alice = try db.run(users.insert(email <- "alice@example.com"))
        _ = try db.run(users.insert(email <- "betsy@example.com", managerId <- alice))

        _ = try db.prepareRowIterator(users.join(managers, on: managers[id] == users[managerId])).map { row in
            row[users[managerId]]
        }
    }

    func test_prepareRowIterator() throws {
        let names = ["a", "b", "c"]
        try insertUsers(names)

        let emailColumn = SQLite.Expression<String>("email")
        let emails = try db.prepareRowIterator(users).map { $0[emailColumn] }

        XCTAssertEqual(names.map({ "\($0)@example.com" }), emails.sorted())
    }

    func test_ambiguousMap() throws {
        let names = ["a", "b", "c"]
        try insertUsers(names)

        let emails = try db.prepare("select email from users", []).map { $0[0] as! String  }

        XCTAssertEqual(names.map({ "\($0)@example.com" }), emails.sorted())
    }

    func test_select_optional() throws {
        let managerId = SQLite.Expression<Int64?>("manager_id")
        let managers = users.alias("managers")

        let alice = try db.run(users.insert(email <- "alice@example.com"))
        _ = try db.run(users.insert(email <- "betsy@example.com", managerId <- alice))

        _ = try db.prepareRowIterator(users.join(managers, on: managers[id] == users[managerId])).map { row in
            row[users[managerId]]
        }
    }

    func test_select_codable() throws {
        let table = Table("codable")
        try db.run(table.create { builder in
            builder.column(SQLite.Expression<Int>("int"))
            builder.column(SQLite.Expression<String>("string"))
            builder.column(SQLite.Expression<Bool>("bool"))
            builder.column(SQLite.Expression<Double>("float"))
            builder.column(SQLite.Expression<Double>("double"))
            builder.column(SQLite.Expression<Date>("date"))
            builder.column(SQLite.Expression<UUID>("uuid"))
            builder.column(SQLite.Expression<String?>("optional"))
            builder.column(SQLite.Expression<Data>("sub"))
        })

        let value1 = TestCodable(int: 1, string: "2", bool: true, float: 3, double: 4,
                                 date: Date(timeIntervalSince1970: 0), uuid: testUUIDValue, optional: nil, sub: nil)
        let value = TestCodable(int: 5, string: "6", bool: true, float: 7, double: 8,
                                date: Date(timeIntervalSince1970: 5000), uuid: testUUIDValue, optional: "optional", sub: value1)
        try db.run(table.insert(value))

        let values: [TestCodable] = try db.prepareRowIterator(table).map({ try $0.decode() })
        XCTAssertEqual(values.count, 1)
        XCTAssertEqual(values[0].int, 5)
        XCTAssertEqual(values[0].string, "6")
        XCTAssertEqual(values[0].bool, true)
        XCTAssertEqual(values[0].float, 7)
        XCTAssertEqual(values[0].double, 8)
        XCTAssertEqual(values[0].date, Date(timeIntervalSince1970: 5000))
        XCTAssertEqual(values[0].uuid, testUUIDValue)
        XCTAssertEqual(values[0].optional, "optional")
        XCTAssertEqual(values[0].sub?.int, 1)
        XCTAssertEqual(values[0].sub?.string, "2")
        XCTAssertEqual(values[0].sub?.bool, true)
        XCTAssertEqual(values[0].sub?.float, 3)
        XCTAssertEqual(values[0].sub?.double, 4)
        XCTAssertEqual(values[0].sub?.date, Date(timeIntervalSince1970: 0))
        XCTAssertNil(values[0].sub?.optional)
        XCTAssertNil(values[0].sub?.sub)
    }

    func test_scalar() throws {
        XCTAssertEqual(0, try db.scalar(users.count))
        XCTAssertEqual(false, try db.scalar(users.exists))

        try insertUsers("alice")
        XCTAssertEqual(1, try db.scalar(users.select(id.average)))
    }

    func test_count_matchesReturnedRows() throws {
        try insertUser("alice", age: 30)
        try insertUser("betsy", age: 30)
        try insertUser("chris", age: 42)
        try insertUsers("dave", "emma")

        let queries: [Table] = [
            users,
            users.filter(age == 30),
            users.select(distinct: age),
            users.select(distinct: age).filter(age == 30),
            users.select(distinct: *),
            users.limit(2),
            users.limit(2, offset: 4),
            users.limit(2, offset: 5)
        ]
        for query in queries {
            let rows = try db.prepareRowIterator(query).map { $0 }
            XCTAssertEqual(rows.count, try db.scalar(query.count), query.asSQL())
        }
    }

    func test_count_groupedQuery_countsGroups() throws {
        try insertUser("alice", age: 30)
        try insertUser("betsy", age: 30)
        try insertUser("chris", age: 30)
        try insertUser("dave", age: 42)

        let grouped = users.group(age).order(age)
        XCTAssertEqual(2, try db.scalar(grouped.count))

        let filteredGroups = users.group(age, having: age == 30)
        XCTAssertEqual(1, try db.scalar(filteredGroups.count))
    }

    func test_count_union_matchesReturnedRows() throws {
        let managerId = SQLite.Expression<Int64?>("manager_id")
        let aliceId = try db.run(users.insert(email <- "alice@example.com", age <- 30))
        _ = try db.run(users.insert(email <- "betsy@example.com", age <- 30, managerId <- aliceId))
        try insertUser("chris", age: 42)
        try insertUsers("dave", "emma")

        let alice = users.filter(email == "alice@example.com")
        let betsy = users.filter(email == "betsy@example.com")
        let chris = users.filter(email == "chris@example.com")
        let age30 = users.filter(age == 30)
        let cte = Table("cte")
        let managers = users.alias("managers")
        let joined = users.join(managers, on: managers[id] == users[managerId])

        let queries: [Table] = [
            alice.select(email).union(betsy.select(email)),
            users.select(email).union(all: true, users.select(email)),
            alice.union(betsy),
            age30.union(alice),
            alice.select(id, email).union(betsy.select(id, email)),
            users.union(all: true, users),
            alice.union(betsy).union(chris),
            alice.union(all: true, alice).union(all: true, betsy),
            alice.union(betsy).order(email.desc),
            users.union(all: true, users).limit(3),
            users.union(all: true, users).limit(3, offset: 8),
            users.union(all: true, users).limit(3, offset: 10),
            users.select(distinct: age).union(users.select(distinct: age)),
            users.select(distinct: age).union(all: true, users.select(distinct: age)),
            users.select(age).union(all: true, users.select(distinct: age)),
            cte.with(cte, as: age30).union(users.filter(age == 42)),
            cte.with(cte, as: age30).union(all: true, cte),
            users.select(email, email).union(users.select(email, email)),
            users.select(email, email).union(all: true, users.select(email, email)),
            joined.union(all: true, joined)
        ]
        for query in queries {
            let rows = try db.prepareRowIterator(query).map { $0 }
            XCTAssertEqual(rows.count, try db.scalar(query.count), query.asSQL())
        }
    }

    func test_pluck() throws {
        let rowid = try db.run(users.insert(email <- "alice@example.com"))
        XCTAssertEqual(rowid, try db.pluck(users)![id])
    }

    func test_insert() throws {
        let id = try db.run(users.insert(email <- "alice@example.com"))
        XCTAssertEqual(1, id)
    }

    func test_insert_many() throws {
        let id = try db.run(users.insertMany([[email <- "alice@example.com"], [email <- "geoff@example.com"]]))
        XCTAssertEqual(2, id)
    }

    func test_insert_many_encodables() throws {
        let table = Table("codable")
        try db.run(table.create { builder in
            builder.column(SQLite.Expression<Int?>("int"))
            builder.column(SQLite.Expression<String?>("string"))
            builder.column(SQLite.Expression<Bool?>("bool"))
            builder.column(SQLite.Expression<Double?>("float"))
            builder.column(SQLite.Expression<Double?>("double"))
            builder.column(SQLite.Expression<Date?>("date"))
            builder.column(SQLite.Expression<UUID?>("uuid"))
        })

        let value1 = TestOptionalCodable(int: 5, string: "6", bool: true, float: 7, double: 8,
                                         date: Date(timeIntervalSince1970: 5000), uuid: testUUIDValue)
        let valueWithNils = TestOptionalCodable(int: nil, string: nil, bool: nil, float: nil, double: nil, date: nil, uuid: nil)
        try db.run(table.insertMany([value1, valueWithNils]))

        let values: [TestOptionalCodable] = try db.prepareRowIterator(table).map({ try $0.decode() })
        XCTAssertEqual(values.count, 2)
    }

    func test_insert_many_encodables_same_count_different_fields() throws {
        let table = Table("codable")
        try db.run(table.create { builder in
            builder.column(SQLite.Expression<Int?>("int"))
            builder.column(SQLite.Expression<String?>("string"))
            builder.column(SQLite.Expression<Bool?>("bool"))
            builder.column(SQLite.Expression<Double?>("float"))
            builder.column(SQLite.Expression<Double?>("double"))
            builder.column(SQLite.Expression<Date?>("date"))
            builder.column(SQLite.Expression<UUID?>("uuid"))
        })

        let value1 = TestOptionalCodable(int: 5, string: nil, bool: nil, float: nil, double: nil, date: nil, uuid: nil)
        let value2 = TestOptionalCodable(int: nil, string: "hello", bool: nil, float: nil, double: nil, date: nil, uuid: nil)
        try db.run(table.insertMany([value1, value2]))

        let values: [TestOptionalCodable] = try db.prepareRowIterator(table).map({ try $0.decode() })
        XCTAssertEqual(values, [value1, value2])
    }

    func test_insert_custom_encodable_type() throws {
        struct TestTypeWithOptionalArray: Codable {
            var myInt: Int
            var myString: String
            var myOptionalArray: [Int]?
        }

        let table = Table("custom_codable")
        try db.run(table.create { builder in
            builder.column(SQLite.Expression<Int?>("myInt"))
            builder.column(SQLite.Expression<String?>("myString"))
            builder.column(SQLite.Expression<String?>("myOptionalArray"))
        })

        let customType = TestTypeWithOptionalArray(myInt: 13, myString: "foo", myOptionalArray: [1, 2, 3])
        try db.run(table.insert(customType))
        let values: [TestTypeWithOptionalArray] = try db.prepareRowIterator(table).map({ try $0.decode() })
        XCTAssertEqual(values.count, 1, "return one optional custom type")

        let customTypeWithNil = TestTypeWithOptionalArray(myInt: 123, myString: "String", myOptionalArray: nil)
        try db.run(table.insert(customTypeWithNil))
        let valuesNil: [TestTypeWithOptionalArray] = try db.prepareRowIterator(table).map({ try $0.decode() })
        XCTAssertEqual(valuesNil.count, 2, "return two custom objects, including one that contains a nil optional")
    }

    func test_insert_dictionary_string_filter_and_decode() throws {
        let key = SQLite.Expression<String>("key")
        let table = Table("dict_strings")
        try db.run(table.create { builder in
            builder.column(key)
        })

        try db.run(table.insert(["key": "Some_Key"]))

        let filtered = try db.prepareRowIterator(table.filter(key == "Some_Key")).map { $0 }
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered[0][key], "Some_Key")
        let decoded: [String: String] = try filtered[0].decode()
        XCTAssertEqual(decoded, ["key": "Some_Key"])
    }

    func test_insert_dictionary_primitive_and_foundation_types() throws {
        func check<T: Value & Codable & Equatable>(_ value: T, columnType: T.Type = T.self) throws where T.Datatype: Equatable {
            let col = SQLite.Expression<T>("value")
            let table = Table("dict_\(String(describing: columnType))_\(UUID().uuidString.prefix(8))")
            try db.run(table.create { builder in
                builder.column(col)
            })
            try db.run(table.insert(["value": value]))
            let filtered = try db.prepareRowIterator(table.filter(col == value)).map { $0 }
            XCTAssertEqual(filtered.count, 1, "filter failed for \(T.self) value \(value)")
            XCTAssertEqual(filtered[0][col], value, "raw value mismatch for \(T.self)")
            let decoded: [String: T] = try filtered[0].decode()
            XCTAssertEqual(decoded, ["value": value], "decode mismatch for \(T.self)")
        }

        try check(42 as Int)
        try check(Int64(9_000_000_000))
        try check(3.5 as Double)
        try check(true as Bool)
        try check(false as Bool)
        try check(Data([0x01, 0x02, 0x03]))
        try check(Date(timeIntervalSince1970: 5000))
        try check(testUUIDValue)

        let floatCol = SQLite.Expression<Double>("value")
        let floatTable = Table("dict_float")
        try db.run(floatTable.create { builder in
            builder.column(floatCol)
        })
        try db.run(floatTable.insert(["value": Float(1.5)]))
        let floatRows = try db.prepareRowIterator(floatTable.filter(floatCol == 1.5)).map { $0 }
        XCTAssertEqual(floatRows.count, 1)
        XCTAssertEqual(floatRows[0][floatCol], 1.5)
        let decodedFloat: [String: Float] = try floatRows[0].decode()
        XCTAssertEqual(decodedFloat, ["value": Float(1.5)])
    }

    func test_update_dictionary_string_and_filter() throws {
        let key = SQLite.Expression<String>("key")
        let table = Table("update_dict")
        try db.run(table.create { builder in
            builder.column(key)
        })

        try db.run(table.insert(["key": "Old_Key"]))
        let updated = try db.run(table.filter(key == "Old_Key").update(["key": "New_Key"]))
        XCTAssertEqual(updated, 1)
        let filtered = try db.prepareRowIterator(table.filter(key == "New_Key")).map { $0 }
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered[0][key], "New_Key")
    }

    func test_generic_codable_wrapper_supported_types_and_json_fallback() throws {
        struct GenericRow<T: Codable & Equatable>: Codable, Equatable {
            let value: T
        }
        struct GenericOptionalRow<T: Codable & Equatable>: Codable, Equatable {
            let value: T?
        }
        struct Nested: Codable, Equatable {
            let name: String
            let count: Int
        }
        enum StringEnum: String, Codable, Equatable {
            case alpha
        }

        func check<T: Value & Codable & Equatable>(_ value: T) throws where T.Datatype: Equatable {
            let col = SQLite.Expression<T>("value")
            let table = Table("gen_\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))")
            try db.run(table.create { $0.column(col) })
            try db.run(table.insert(GenericRow(value: value)))
            let rows = try db.prepareRowIterator(table.filter(col == value)).map { $0 }
            XCTAssertEqual(rows.count, 1, "filter failed for \(T.self)")
            XCTAssertEqual(try rows[0].decode(), GenericRow(value: value))
        }

        try check("Some_Key")
        try check(42 as Int)
        try check(Int64(9_000_000_000))
        try check(3.25 as Double)
        try check(true as Bool)
        try check(false as Bool)

        let floatCol = SQLite.Expression<Double>("value")
        let floatTable = Table("gen_float")
        try db.run(floatTable.create { $0.column(floatCol) })
        try db.run(floatTable.insert(GenericRow(value: Float(2.5))))
        let floatRows = try db.prepareRowIterator(floatTable.filter(floatCol == 2.5)).map { $0 }
        XCTAssertEqual(floatRows.count, 1)
        XCTAssertEqual(try floatRows[0].decode(), GenericRow(value: Float(2.5)))

        let optStrCol = SQLite.Expression<String?>("value")
        let optStrTable = Table("gen_opt_str")
        try db.run(optStrTable.create { $0.column(optStrCol) })
        try db.run(optStrTable.insert(GenericRow<String?>(value: "hello")))
        try db.run(optStrTable.insert(GenericRow<String?>(value: nil)))
        let optRows: [GenericRow<String?>] = try db.prepareRowIterator(optStrTable).map { try $0.decode() }
        XCTAssertEqual(optRows, [GenericRow<String?>(value: "hello"), GenericRow<String?>(value: nil)])
        let rawOptValues = try db.prepareRowIterator(optStrTable).map { $0[optStrCol] }
        XCTAssertEqual(rawOptValues, ["hello", nil])

        let dictOptTable = Table("dict_opt_str")
        let colA = SQLite.Expression<String?>("a")
        let colB = SQLite.Expression<String?>("b")
        try db.run(dictOptTable.create {
            $0.column(colA)
            $0.column(colB)
        })
        try db.run(dictOptTable.insert(["a": "hello", "b": nil] as [String: String?]))
        let dictOptRow = try XCTUnwrap(try db.pluck(dictOptTable))
        XCTAssertEqual(dictOptRow[colA], "hello")
        XCTAssertNil(dictOptRow[colB])

        let optPropTable = Table("gen_opt_prop")
        try db.run(optPropTable.create { $0.column(optStrCol) })
        try db.run(optPropTable.insertMany([
            GenericOptionalRow<String>(value: "present"),
            GenericOptionalRow<String>(value: nil)
        ]))
        let optPropRows: [GenericOptionalRow<String>] = try db.prepareRowIterator(optPropTable).map { try $0.decode() }
        XCTAssertEqual(optPropRows, [GenericOptionalRow<String>(value: "present"), GenericOptionalRow<String>(value: nil)])

        let textCol = SQLite.Expression<String>("value")
        let nestedTable = Table("gen_nested")
        try db.run(nestedTable.create { $0.column(textCol) })
        let nested = Nested(name: "item", count: 3)
        try db.run(nestedTable.insert(GenericRow(value: nested)))
        let nestedRow = try XCTUnwrap(try db.pluck(nestedTable))
        XCTAssertEqual(try nestedRow.decode(), GenericRow(value: nested))

        let arrayTable = Table("gen_array")
        try db.run(arrayTable.create { $0.column(textCol) })
        try db.run(arrayTable.insert(GenericRow(value: [1, 2, 3])))
        let arrayRow = try XCTUnwrap(try db.pluck(arrayTable))
        XCTAssertEqual(try arrayRow.decode(), GenericRow(value: [1, 2, 3]))

        let enumTable = Table("gen_enum")
        try db.run(enumTable.create { $0.column(textCol) })
        try db.run(enumTable.insert(GenericRow(value: StringEnum.alpha)))
        let enumRow = try XCTUnwrap(try db.pluck(enumTable))
        XCTAssertEqual(enumRow[textCol], "\"alpha\"")
        XCTAssertEqual(try enumRow.decode(), GenericRow(value: StringEnum.alpha))

        let quotedCol = SQLite.Expression<String>("a\"b")
        let quotedTable = Table("dict_quoted_col")
        try db.run(quotedTable.create { $0.column(quotedCol) })
        try db.run(quotedTable.insert(["a\"b": "value"]))
        let quotedRow = try XCTUnwrap(try db.pluck(quotedTable.filter(quotedCol == "value")))
        XCTAssertEqual(try quotedRow.decode() as [String: String], ["a\"b": "value"])
    }

    func test_generic_codable_wrapper_unsupported_integer_types_match_direct_errors() throws {
        struct GenericRow<T: Codable>: Codable {
            let value: T
        }
        struct DirectInt8: Codable { let value: Int8 }
        struct DirectInt16: Codable { let value: Int16 }
        struct DirectInt32: Codable { let value: Int32 }
        struct DirectUInt: Codable { let value: UInt }
        struct DirectUInt8: Codable { let value: UInt8 }
        struct DirectUInt16: Codable { let value: UInt16 }
        struct DirectUInt32: Codable { let value: UInt32 }
        struct DirectUInt64: Codable { let value: UInt64 }

        let col = SQLite.Expression<Int64>("value")
        let table = Table("unsupported_ints")
        try db.run(table.create { $0.column(col) })
        try db.run(table.insert(col <- 1))
        let row = try XCTUnwrap(try db.pluck(table))

        func assertEncodingError<D: Encodable, G: Encodable>(_ direct: D, _ generic: G, typeName: String) {
            var directDesc: String?
            var genericDesc: String?
            XCTAssertThrowsError(try table.insert(direct), "expected EncodingError for direct \(typeName)") { error in
                if case let EncodingError.invalidValue(_, ctx) = error { directDesc = ctx.debugDescription }
            }
            XCTAssertThrowsError(try table.insert(generic), "expected EncodingError for generic \(typeName)") { error in
                if case let EncodingError.invalidValue(_, ctx) = error { genericDesc = ctx.debugDescription }
            }
            XCTAssertNotNil(directDesc, "expected EncodingError for direct \(typeName)")
            XCTAssertEqual(genericDesc, directDesc, "encoding error mismatch for \(typeName)")
        }

        func assertDecodingError<D: Decodable, G: Decodable>(_ direct: D.Type, _ generic: G.Type, typeName: String) {
            var directDesc: String?
            var genericDesc: String?
            XCTAssertThrowsError(try row.decode() as D, "expected DecodingError for direct \(typeName)") { error in
                if case let DecodingError.typeMismatch(_, ctx) = error { directDesc = ctx.debugDescription }
            }
            XCTAssertThrowsError(try row.decode() as G, "expected DecodingError for generic \(typeName)") { error in
                if case let DecodingError.typeMismatch(_, ctx) = error { genericDesc = ctx.debugDescription }
            }
            XCTAssertNotNil(directDesc, "expected DecodingError for direct \(typeName)")
            XCTAssertEqual(genericDesc, directDesc, "decoding error mismatch for \(typeName)")
        }

        assertEncodingError(DirectInt8(value: 1), GenericRow<Int8>(value: 1), typeName: "Int8")
        assertEncodingError(DirectInt16(value: 1), GenericRow<Int16>(value: 1), typeName: "Int16")
        assertEncodingError(DirectInt32(value: 1), GenericRow<Int32>(value: 1), typeName: "Int32")
        assertEncodingError(DirectUInt(value: 1), GenericRow<UInt>(value: 1), typeName: "UInt")
        assertEncodingError(DirectUInt8(value: 1), GenericRow<UInt8>(value: 1), typeName: "UInt8")
        assertEncodingError(DirectUInt16(value: 1), GenericRow<UInt16>(value: 1), typeName: "UInt16")
        assertEncodingError(DirectUInt32(value: 1), GenericRow<UInt32>(value: 1), typeName: "UInt32")
        assertEncodingError(DirectUInt64(value: 1), GenericRow<UInt64>(value: 1), typeName: "UInt64")

        assertDecodingError(DirectInt8.self, GenericRow<Int8>.self, typeName: "Int8")
        assertDecodingError(DirectInt16.self, GenericRow<Int16>.self, typeName: "Int16")
        assertDecodingError(DirectInt32.self, GenericRow<Int32>.self, typeName: "Int32")
        assertDecodingError(DirectUInt.self, GenericRow<UInt>.self, typeName: "UInt")
        assertDecodingError(DirectUInt8.self, GenericRow<UInt8>.self, typeName: "UInt8")
        assertDecodingError(DirectUInt16.self, GenericRow<UInt16>.self, typeName: "UInt16")
        assertDecodingError(DirectUInt32.self, GenericRow<UInt32>.self, typeName: "UInt32")
        assertDecodingError(DirectUInt64.self, GenericRow<UInt64>.self, typeName: "UInt64")
    }

    func test_codable_join_optional_and_generic_optional_columns() throws {
        struct Nested: Codable, Equatable {
            let name: String
            let count: Int
        }
        struct JoinedOptional: Codable, Equatable {
            let created_at: Date?
            let payload: Data?
            let token: UUID?
            let meta: Nested?
            let title: String?
        }
        struct GenericOptionalRow<T: Codable & Equatable>: Codable, Equatable {
            let title: T?
        }

        let uid = SQLite.Expression<Int64>("uid")
        let pid = SQLite.Expression<Int64>("pid")
        let createdAt = SQLite.Expression<Date?>("created_at")
        let payload = SQLite.Expression<Data?>("payload")
        let token = SQLite.Expression<UUID?>("token")
        let meta = SQLite.Expression<String?>("meta")
        let title = SQLite.Expression<String?>("title")

        let usersTable = Table("join_users")
        let postsTable = Table("join_posts")
        try db.run(usersTable.create {
            $0.column(uid)
            $0.column(createdAt)
            $0.column(payload)
            $0.column(token)
            $0.column(meta)
        })
        try db.run(postsTable.create {
            $0.column(pid)
            $0.column(title)
        })

        let expectedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let expectedData = Data([0x0A, 0x0B, 0x0C])
        let expectedNested = Nested(name: "hello", count: 7)
        let encodedMeta = String(data: try JSONEncoder().encode(expectedNested), encoding: .utf8)

        try db.run(usersTable.insert(uid <- 1, createdAt <- expectedDate, payload <- expectedData,
                                     token <- testUUIDValue, meta <- encodedMeta))
        try db.run(postsTable.insert(pid <- 1, title <- "Post 1"))

        try db.run(usersTable.insert(uid <- 2, createdAt <- nil, payload <- nil, token <- nil, meta <- nil))
        try db.run(postsTable.insert(pid <- 2, title <- nil))

        let joined = usersTable.join(postsTable, on: usersTable[uid] == postsTable[pid]).order(usersTable[uid])
        let rows = try db.prepareRowIterator(joined).map { $0 }
        XCTAssertEqual(rows.count, 2)

        XCTAssertEqual(
            try rows[0].decode() as JoinedOptional,
            JoinedOptional(created_at: expectedDate, payload: expectedData, token: testUUIDValue,
                           meta: expectedNested, title: "Post 1")
        )
        XCTAssertEqual(try rows[0].decode() as GenericOptionalRow<String>, GenericOptionalRow(title: "Post 1"))

        XCTAssertEqual(
            try rows[1].decode() as JoinedOptional,
            JoinedOptional(created_at: nil, payload: nil, token: nil, meta: nil, title: nil)
        )
        XCTAssertEqual(try rows[1].decode() as GenericOptionalRow<String>, GenericOptionalRow(title: nil))
    }

    func test_generic_codable_foundation_double_optional_and_json_fallbacks() throws {
        struct GenericRow<T: Codable & Equatable>: Codable, Equatable {
            let value: T
        }
        enum IntEnum: Int, Codable, Equatable {
            case one = 1
            case two = 2
        }

        func checkFoundation<T: Value & Codable & Equatable>(_ value: T, name: String) throws where T.Datatype: Equatable {
            let reqCol = SQLite.Expression<T>("value")
            let reqTable = Table("gen_req_\(name)")
            try db.run(reqTable.create { $0.column(reqCol) })
            try db.run(reqTable.insert(GenericRow(value: value)))
            let reqRow = try XCTUnwrap(try db.pluck(reqTable.filter(reqCol == value)))
            XCTAssertEqual(try reqRow.decode(), GenericRow(value: value))

            let optCol = SQLite.Expression<T?>("value")
            let optTable = Table("gen_opt_\(name)")
            try db.run(optTable.create { $0.column(optCol) })
            try db.run(optTable.insert(GenericRow<T?>(value: value)))
            try db.run(optTable.insert(GenericRow<T?>(value: nil)))
            let optRows: [GenericRow<T?>] = try db.prepareRowIterator(optTable).map { try $0.decode() }
            XCTAssertEqual(optRows, [GenericRow<T?>(value: value), GenericRow<T?>(value: nil)])
        }

        try checkFoundation(Data([0x01, 0x02, 0x03]), name: "data")
        try checkFoundation(Date(timeIntervalSince1970: 12_345), name: "date")
        try checkFoundation(testUUIDValue, name: "uuid")

        let textCol = SQLite.Expression<String>("value")
        let intEnumTable = Table("gen_int_enum")
        try db.run(intEnumTable.create { $0.column(textCol) })
        try db.run(intEnumTable.insert(GenericRow(value: IntEnum.two)))
        let intEnumRow = try XCTUnwrap(try db.pluck(intEnumTable))
        XCTAssertEqual(intEnumRow[textCol], "2")
        XCTAssertEqual(try intEnumRow.decode(), GenericRow(value: IntEnum.two))

        let url = try XCTUnwrap(URL(string: "https://example.com/path"))
        let urlTable = Table("gen_url")
        try db.run(urlTable.create { $0.column(textCol) })
        try db.run(urlTable.insert(GenericRow(value: url)))
        let urlRow = try XCTUnwrap(try db.pluck(urlTable))
        XCTAssertEqual(try urlRow.decode(), GenericRow(value: url))

        let optTextCol = SQLite.Expression<String?>("value")
        let doubleOptTable = Table("gen_double_opt")
        try db.run(doubleOptTable.create { $0.column(optTextCol) })
        try db.run(doubleOptTable.insert(GenericRow<String??>(value: .some(nil))))
        let doubleOptRow = try XCTUnwrap(try db.pluck(doubleOptTable))
        XCTAssertNil(doubleOptRow[optTextCol])
        let decodedDoubleOpt: GenericRow<String??> = try doubleOptRow.decode()
        XCTAssertEqual(decodedDoubleOpt, GenericRow<String??>(value: nil))
    }

    func test_decode_if_present_missing_null_and_wrong_type_columns() throws {
        struct Nested: Codable, Equatable {
            let name: String
        }
        struct DirectStrOpt: Codable, Equatable { let a: String? }
        struct GenericOpt<T: Codable & Equatable>: Codable, Equatable { let a: T? }
        struct DirectDataOpt: Codable, Equatable { let a: Data? }
        struct DirectDateOpt: Codable, Equatable { let a: Date? }
        struct DirectUUIDOpt: Codable, Equatable { let a: UUID? }
        struct DirectNestedOpt: Codable, Equatable { let a: Nested? }

        let colA = SQLite.Expression<Int64?>("a")
        let colOther = SQLite.Expression<Int64>("other")
        let wrongTable = Table("dip_wrong")
        let missingTable = Table("dip_missing")
        try db.run(wrongTable.create { $0.column(colA) })
        try db.run(missingTable.create { $0.column(colOther) })

        try db.run(wrongTable.insert(colA <- 1))
        try db.run(wrongTable.insert(colA <- nil))
        try db.run(missingTable.insert(colOther <- 1))

        let rows = try db.prepareRowIterator(wrongTable).map { $0 }
        let wrongTypeRow = rows[0]
        let nullRow = rows[1]
        let missingRow = try XCTUnwrap(try db.pluck(missingTable))

        for row in [wrongTypeRow, nullRow, missingRow] {
            XCTAssertNil((try row.decode() as DirectStrOpt).a)
            XCTAssertNil((try row.decode() as GenericOpt<String>).a)
            XCTAssertNil((try row.decode() as DirectDataOpt).a)
            XCTAssertNil((try row.decode() as DirectDateOpt).a)
            XCTAssertNil((try row.decode() as DirectUUIDOpt).a)
            XCTAssertNil((try row.decode() as DirectNestedOpt).a)
        }

        XCTAssertNil((try nullRow.decode() as GenericOpt<UInt64>).a)
        XCTAssertNil((try missingRow.decode() as GenericOpt<UInt64>).a)
        XCTAssertThrowsError(try wrongTypeRow.decode() as GenericOpt<UInt64>) { error in
            guard case DecodingError.typeMismatch = error else {
                return XCTFail("expected DecodingError.typeMismatch, got \(error)")
            }
        }
    }

    func test_upsert() throws {
        try XCTSkipUnless(db.satisfiesMinimumVersion(minor: 24))
        let fetchAge = { () throws -> Int? in
            try self.db.pluck(self.users.filter(self.email == "alice@example.com")).flatMap { $0[self.age] }
        }

        let id = try db.run(users.upsert(email <- "alice@example.com", age <- 30, onConflictOf: email))
        XCTAssertEqual(1, id)
        XCTAssertEqual(30, try fetchAge())

        let nextId = try db.run(users.upsert(email <- "alice@example.com", age <- 42, onConflictOf: email))
        XCTAssertEqual(1, nextId)
        XCTAssertEqual(42, try fetchAge())
    }

    func test_update() throws {
        let changes = try db.run(users.update(email <- "alice@example.com"))
        XCTAssertEqual(0, changes)
    }

    func test_delete() throws {
        let changes = try db.run(users.delete())
        XCTAssertEqual(0, changes)
    }

    func test_union() throws {
        let expectedIDs = [
            try db.run(users.insert(email <- "alice@example.com")),
            try db.run(users.insert(email <- "sally@example.com"))
        ]

        let query1 = users.filter(email == "alice@example.com")
        let query2 = users.filter(email == "sally@example.com")

        let actualIDs = try db.prepareRowIterator(query1.union(query2)).map { $0[id] }
        XCTAssertEqual(expectedIDs, actualIDs)

        let query3 = users.select(users[*], SQLite.Expression<Int>(literal: "1 AS weight")).filter(email == "sally@example.com")
        let query4 = users.select(users[*], SQLite.Expression<Int>(literal: "2 AS weight")).filter(email == "alice@example.com")

        let sql = query3.union(query4).order(SQLite.Expression<Int>(literal: "weight")).asSQL()
        XCTAssertEqual(sql,
        """
        SELECT "users".*, 1 AS weight FROM "users" WHERE ("email" = 'sally@example.com') UNION \
        SELECT "users".*, 2 AS weight FROM "users" WHERE ("email" = 'alice@example.com') ORDER BY weight
        """)

        let orderedIDs = try db.prepareRowIterator(query3.union(query4).order(SQLite.Expression<Int>(literal: "weight"), email)).map { $0[id] }
        XCTAssertEqual(Array(expectedIDs.reversed()), orderedIDs)
    }

    func test_no_such_column() throws {
        let doesNotExist = SQLite.Expression<String>("doesNotExist")
        try insertUser("alice")
        let row = try db.pluck(users.filter(email == "alice@example.com"))!

        XCTAssertThrowsError(try row.get(doesNotExist)) { error in
            if case QueryError.noSuchColumn(let name, _) = error {
                XCTAssertEqual("\"doesNotExist\"", name)
            } else {
                XCTFail("unexpected error: \(error)")
            }
        }
    }

    func test_catchConstraintError() throws {
        try db.run(users.insert(email <- "alice@example.com"))
        do {
            try db.run(users.insert(email <- "alice@example.com"))
            XCTFail("expected error")
        } catch let Result.error(_, code) where code == SQLITE_CONSTRAINT {
            // expected
        } catch let error {
            XCTFail("unexpected error: \(error)")
        }
    }

    func test_extendedErrorCodes_catchConstraintError() throws {
        db.usesExtendedErrorCodes = true
        try db.run(users.insert(email <- "alice@example.com"))
        do {
            try db.run(users.insert(email <- "alice@example.com"))
            XCTFail("expected error")
        } catch let Result.extendedError(_, extendedCode) where extendedCode == 2_067 {
            // SQLITE_CONSTRAINT_UNIQUE expected
        } catch let error {
            XCTFail("unexpected error: \(error)")
        }
    }

    // https://github.com/stephencelis/SQLite.swift/issues/285
    func test_order_by_random() throws {
        try insertUsers(["a", "b", "c'"])
        let result = try db.prepareRowIterator(users.select(email).order(SQLite.Expression<Int>.random()).limit(1)).map { row in row }
        XCTAssertEqual(1, result.count)
    }

    func test_with_recursive() throws {
        let nodes = Table("nodes")
        let id = SQLite.Expression<Int64>("id")
        let parent = SQLite.Expression<Int64?>("parent")
        let value = SQLite.Expression<Int64>("value")

        try db.run(nodes.create { builder in
            builder.column(id)
            builder.column(parent)
            builder.column(value)
        })

        try db.run(nodes.insertMany([
            [id <- 0, parent <- nil, value <- 2],
            [id <- 1, parent <- 0, value <- 4],
            [id <- 2, parent <- 0, value <- 9],
            [id <- 3, parent <- 2, value <- 8],
            [id <- 4, parent <- 2, value <- 7],
            [id <- 5, parent <- 4, value <- 3]
        ]))

        // Compute the sum of the values of node 5 and its ancestors
        let ancestors = Table("ancestors")
        let sum = try db.scalar(
            ancestors
                .select(value.sum)
                .with(ancestors,
                      columns: [id, parent, value],
                      recursive: true,
                      as: nodes
                        .where(id == 5)
                        .union(all: true,
                               nodes.join(ancestors, on: nodes[id] == ancestors[parent])
                                    .select(nodes[id], nodes[parent], nodes[value])
                              )
                     )
        )

        XCTAssertEqual(21, sum)
    }

    /// Verify that `*` is properly expanded in a SELECT statement following a WITH clause.
    func test_with_glob_expansion() throws {
        let names = Table("names")
        let name = SQLite.Expression<String>("name")
        try db.run(names.create { builder in
            builder.column(email)
            builder.column(name)
        })

        try db.run(users.insert(email <- "alice@example.com"))
        try db.run(names.insert(email <- "alice@example.com", name <- "Alice"))

        // WITH intermediate AS ( SELECT ... ) SELECT * FROM intermediate
        let intermediate = Table("intermediate")
        let rows = try db.prepareRowIterator(
            intermediate
                .with(intermediate,
                      as: users
                        .select([id, users[email], name])
                        .join(names, on: names[email] == users[email])
                        .where(users[email] == "alice@example.com")
                     )).map { $0 }

        // There should be at least one row in the result.
        let row = try XCTUnwrap(rows.first)

        // Verify the column names
        XCTAssertEqual(row.columnNames.count, 3)
        XCTAssertNotNil(row[id])
        XCTAssertNotNil(row[name])
        XCTAssertNotNil(row[email])
    }

    func test_select_ntile_function() throws {
        let users = Table("users")

        try insertUser("Joey")
        try insertUser("Timmy")
        try insertUser("Jimmy")
        try insertUser("Billy")

        let bucket = ntile(1, id.asc)
        let buckets = try db.prepareRowIterator(users.select(id, bucket)).map({ $0[bucket] })
        for bucket in buckets {
            XCTAssertEqual(bucket, 1) // only 1 window
        }
    }

    func test_select_cume_dist_function() throws {
        let users = Table("users")

        try insertUser("Joey")
        try insertUser("Timmy")
        try insertUser("Jimmy")
        try insertUser("Billy")

        let cumeDist = cumeDist(email)
        let results = try db.prepareRowIterator(users.select(id, cumeDist)).map {
            $0[cumeDist]
        }
        XCTAssertEqual([0.25, 0.5, 0.75, 1], results)
    }

    func test_select_window_row_number() throws {
        let users = Table("users")

        try insertUser("Billy")
        try insertUser("Jimmy")
        try insertUser("Joey")
        try insertUser("Timmy")

        let rowNumber = rowNumber(email.asc)
        var expectedRowNum = 1

        let rowNumbers = try db.prepareRowIterator(users.select(id, rowNumber)).map {
            // should retrieve row numbers in order of INSERT above
            $0[rowNumber]
        }
        for rowNumber in rowNumbers {
            XCTAssertEqual(rowNumber, expectedRowNum)
            expectedRowNum += 1
        }
    }

    func test_select_window_ranking() throws {
        let users = Table("users")

        try insertUser("Billy")
        try insertUser("Jimmy")
        try insertUser("Joey")
        try insertUser("Timmy")

        let percentRank = percentRank(email)
        let actualPercentRank: [Int] = try db.prepareRowIterator(users.select(id, percentRank)).map {
            Int($0[percentRank] * 100)
        }
        XCTAssertEqual([0, 33, 66, 100], actualPercentRank)

        let rank = rank(email)
        let actualRank: [Int] = try db.prepareRowIterator(users.select(id, rank)).map {
            $0[rank]
        }
        XCTAssertEqual([1, 2, 3, 4], actualRank)

        let denseRank = denseRank(email)
        let actualDenseRank: [Int] = try db.prepareRowIterator(users.select(id, denseRank)).map {
            $0[denseRank]
        }
        XCTAssertEqual([1, 2, 3, 4], actualDenseRank)
    }

    func test_select_window_values() throws {
        let users = Table("users")

        try insertUser("Billy")
        try insertUser("Jimmy")
        try insertUser("Joey")
        try insertUser("Timmy")

        let firstValue = email.firstValue(email.desc)
        let values = try db.prepareRowIterator(users.select(id, firstValue)).map {
            $0[firstValue]
        }
        XCTAssertEqual(values, Array(repeating: "Timmy@example.com", count: 4)) // should grab last email alphabetically

        let lastValue = email.lastValue(email.asc)
        var row = try db.pluck(users.select(id, lastValue))!
        XCTAssertEqual(row[lastValue], "Billy@example.com")

        let nthValue = email.value(1, email.asc)
        row = try db.pluck(users.select(id, nthValue))!
        XCTAssertEqual(row[nthValue], "Billy@example.com")
    }
}

extension Connection {
    func satisfiesMinimumVersion(minor: Int, patch: Int = 0) -> Bool {
        guard let version = try? scalar("SELECT sqlite_version()") as? String else { return false }
        let components = version.split(separator: ".", maxSplits: 3).compactMap { Int($0) }
        guard components.count == 3 else { return false }

        return components[1] >= minor && components[2] >= patch
    }
}
