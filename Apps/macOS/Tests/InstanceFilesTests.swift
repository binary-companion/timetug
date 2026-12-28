import XCTest
@testable import TimeTug

final class InstanceFilesTests: XCTestCase {
    func testOnlyOneHolderAtATime() throws {
        let files = InstanceFiles(directory: try makeTemporaryDirectory("InstanceFilesTests"))
        var first = InstanceLock.acquire(at: files.lockURL)
        XCTAssertNotNil(first)
        XCTAssertNil(InstanceLock.acquire(at: files.lockURL))
        first = nil
        XCTAssertNotNil(InstanceLock.acquire(at: files.lockURL))
    }

    func testAcquireCreatesTheDirectory() throws {
        let nested = try makeTemporaryDirectory("InstanceFilesTests").appendingPathComponent("a/b", isDirectory: true)
        XCTAssertNotNil(InstanceLock.acquire(at: InstanceFiles(directory: nested).lockURL))
    }

    func testRecordsRoundTrip() throws {
        let files = InstanceFiles(directory: try makeTemporaryDirectory("InstanceFilesTests"))
        let info = InstanceInfo(bundleID: "com.timetug.app", version: "2.0.0", build: "7", distribution: .appStore)
        files.write(info, to: files.recordURL)
        XCTAssertEqual(files.read(files.recordURL), info)
    }

    func testMissingOrCorruptRecordsReadAsNil() throws {
        let files = InstanceFiles(directory: try makeTemporaryDirectory("InstanceFilesTests"))
        XCTAssertNil(files.read(files.recordURL))
        try "not json".write(to: files.recordURL, atomically: true, encoding: .utf8)
        XCTAssertNil(files.read(files.recordURL))
    }
}
