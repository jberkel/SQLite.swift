import SQLite

let table = Table("test")
let name = Expression<String>("name")

let db = try Connection("db.sqlite", readonly: true)
print("\(db.sqliteVersion)")

let names = try db.prepareRowIterator(table).map { $0[name] }

for name in names {
    print(name)
}
