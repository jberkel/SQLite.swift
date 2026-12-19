import XCTest
import SQLite

class FoundationTests: XCTestCase {
    func testDataFromBlob() {
        let data = Data([1, 2, 3])
        let blob = data.datatypeValue
        XCTAssertEqual([1, 2, 3], blob.bytes)
    }

    func testBlobToData() {
        let blob = Blob(bytes: [1, 2, 3])
        let data = Data.fromDatatypeValue(blob)
        XCTAssertEqual(Data([1, 2, 3]), data)
    }

    func testStringFromUUID() {
        let uuid = UUID(uuidString: "4ABE10C9-FF12-4CD4-90C1-4B429001BAD3")!
        let string = uuid.datatypeValue
        XCTAssertEqual("4ABE10C9-FF12-4CD4-90C1-4B429001BAD3", string)
    }

    func testUUIDFromString() {
        let string = "4ABE10C9-FF12-4CD4-90C1-4B429001BAD3"
        let uuid = UUID.fromDatatypeValue(string)
        XCTAssertEqual(UUID(uuidString: "4ABE10C9-FF12-4CD4-90C1-4B429001BAD3"), uuid)
    }

    func testURLFromString() {
        let string = "http://foo.com"
        let url = URL.fromDatatypeValue(string)
        XCTAssertEqual(URL(string: string), url)
    }

    func testStringFromURL() {
        let url = URL(string: "http://foo.com")!
        let string = url.datatypeValue
        XCTAssertEqual("http://foo.com", string)
    }

    func testDateFromString() {
        let string = "2010-10-02T10:02:01.000"
        let date = Date.fromDatatypeValue(string)
        XCTAssertEqual("2010-10-02T10:02:01Z", date.ISO8601Format())
    }

    func testStringFromDate() {
        let date = Date(timeIntervalSince1970: 0)
        let string = date.datatypeValue
        XCTAssertEqual("1970-01-01T00:00:00.000", string)
    }

    func testDateFromStringISO8601_2004() {
        // ISO 8601:2000/2004 omitted the "T"
        let string = "2010-10-02 15:09:00"
        let date = Date.fromDatatypeValue(string)
        XCTAssertEqual("2010-10-02T15:09:00Z", date.ISO8601Format())
    }

    func testDateFromStringISO8601_2004_fractionalSeconds() {
        let string = "2010-10-02 15:09:00.000"
        let date = Date.fromDatatypeValue(string)
        XCTAssertEqual("2010-10-02T15:09:00Z", date.ISO8601Format())
    }
}
