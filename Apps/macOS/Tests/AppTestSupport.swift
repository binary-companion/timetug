import Foundation
import XCTest

/// Polls `condition` on the main actor for up to two seconds.
@MainActor
func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<200 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertTrue(condition(), "timed out waiting", file: file, line: line)
}

/// Polls `condition` from a background test task until it is true or the timeout passes.
func eventually(timeout: TimeInterval = 20, _ condition: @Sendable () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// Waits for work the test setup started to settle before checking that nothing more happened.
func settle() async { try? await Task.sleep(for: .milliseconds(600)) }

extension XCTestCase {
    /// A fresh UserDefaults suite name, removed when the test ends.
    func makeTemporarySuiteName(_ name: String = "timetug-tests") -> String {
        let suite = "\(name)-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return suite
    }

    /// A fresh UserDefaults suite, removed when the test ends.
    func makeTemporaryDefaults(_ name: String = "timetug-tests") -> (defaults: UserDefaults, name: String) {
        let suite = makeTemporarySuiteName(name)
        return (UserDefaults(suiteName: suite)!, suite)
    }

    /// A fresh directory in the system temporary folder, created now and removed when the test ends.
    func makeTemporaryDirectory(_ name: String = "timetug-tests") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
}

/// A value several threads read and write.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func get() -> Value { lock.withLock { value } }
    func update(_ change: (inout Value) -> Void) { lock.withLock { change(&value) } }
}

/// Hands out a different feed URL on each call; the engine keys iCal accounts by host.
final class LinkBox: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> String { lock.withLock { n += 1; return "https://feed\(n).example.com/\(n).ics" } }
}
