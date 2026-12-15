import Foundation
import TimeTugKit
import XCTest
@testable import TimeTug

/// The `timetug-shared` 3.0 adoption must not touch a byte on disk or move an instant across the bridge: the app can roll
/// back to a 2.x build (or forward again) with no migration. The expected bytes were captured from the released 2.1.11
/// engine, so what is pinned is 2.1.11's output. The persisted-format tests (the ledger and dedup rewrites) were run
/// unchanged against both 2.1.11 and the 3.0 candidate and passed on both; that held at 7d77982, where the file used
/// only API common to the two. At the branch tip the file builds against 3.0 only (its `EngineConfig` has no
/// `textGeneration`/`systemCalendar` flags), so it no longer compiles against 2.x as it stands. Green on 3.0 means it
/// reads what 2.1.11 wrote and writes it back unchanged.
///
/// Inputs use far-future reference-date numbers (seconds since 2001-01-01, Foundation's `Date` zero) so the ledger's
/// pruning (`end > now`, `recordedAt` within seven days) never makes them stale.
final class PersistedFormatCompatibilityTests: XCTestCase {
    private static let legacyFixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("Fixtures/legacy-data", isDirectory: true)

    /// A ledger as the Swift engine wrote it (pretty, escaped slashes) with fractional and pre-2001 numbers.
    private static let swiftLedger = """
    {
      "records" : {
        "s\\/a\\/1800000000" : {
          "end" : 4000000000,
          "entry" : {
            "fired" : {

            }
          },
          "recordedAt" : 3999000000
        },
        "s\\/b\\/1800000000" : {
          "end" : 4000000000.25,
          "entry" : {
            "snoozed" : {
              "until" : -1.5
            }
          },
          "recordedAt" : 3999000000.125
        },
        "sample meeting c|1800000000|1800001800" : {
          "end" : 4000000000.0015,
          "entry" : {
            "snoozed" : {
              "until" : 3999000300.5
            }
          },
          "recordedAt" : 3999000000.999
        }
      }
    }
    """

    /// Dedup state as the Swift engine wrote it: one recent lesson, one from before 2001, one cached verdict.
    private static let swiftDedup = """
    {"lessons":{"lessons":[{"calendarKeyA":"s/x","calendarKeyB":"s/y","decision":"same","lastUsed":3999000000.75,\
    "signalsA":"bare","signalsB":"bare","titleA":"sample a","titleB":"sample b"},{"calendarKeyA":"s/p","calendarKeyB":\
    "s/q","decision":"different","lastUsed":-1.5,"signalsA":"bare","signalsB":"bare","titleA":"old a","titleB":"old b"}]},\
    "verdicts":{"entries":{"r":{"answer":"same","decidedAt":3999000000,"end":4000000000,"engine":{"displayName":"E",\
    "id":"e","isOnDevice":true}}}}}
    """

    /// What the released 2.1.11 engine writes back after opening `swiftLedger` (captured, not hand-written): compact,
    /// unescaped slashes, reference-date seconds at millisecond precision (so `3999000300.5` comes back as
    /// `3999000300.4999995`).
    private static let sharedLedger = #"{"records":{"s/a/1800000000":{"end":4000000000,"entry":{"fired":{}},"recordedAt":3999000000},"# +
        #""s/b/1800000000":{"end":4000000000.25,"entry":{"snoozed":{"until":-1.5}},"recordedAt":3999000000.125},"# +
        #""sample meeting c|1800000000|1800001800":{"end":4000000000.0015,"entry":{"snoozed":{"until":3999000300.4999995}},"# +
        #""recordedAt":3999000000.999}}}"#

    /// What the released 2.1.11 engine writes back after opening `sharedLedger`: 2.x itself settles one launch later
    /// (`3999000300.4999995` becomes `3999000300.499999`), then stays put. Captured, not hand-written.
    private static let sharedLedgerRewritten = sharedLedger.replacingOccurrences(of: "3999000300.4999995", with: "3999000300.499999")

    /// What the released 2.1.11 engine writes back after opening `swiftDedup` (captured, not hand-written): the lesson
    /// last used before 2001 is pruned and the cached verdict is dropped, as 2.x does.
    private static let sharedDedup = #"{"lessons":{"lessons":[{"titleA":"sample a","titleB":"sample b","calendarKeyA":"s/x","# +
        #""calendarKeyB":"s/y","signalsA":"bare","signalsB":"bare","decision":"same","lastUsed":3999000000.75}]},"# +
        #""verdicts":{"entries":{}}}"#

    private let utc = TimeZone(identifier: "UTC")!

    // MARK: - Files, both directions

    func testTheEngineRewritesSwiftFormatFilesToTheBytesShared2Writes() async throws {
        let directory = try dataDirectory(ledger: Self.swiftLedger, dedup: Self.swiftDedup)
        let ledgerKeys = try await openAndClose(directory)

        XCTAssertEqual(ledgerKeys, 3)
        XCTAssertEqual(try text(directory, "takeover-ledger.json"), Self.sharedLedger)
        XCTAssertEqual(try text(directory, "dedup-state.json"), Self.sharedDedup)
        try assertUntouched(directory, ["accounts.json", "sync-state.json"])
    }

    /// The other direction: a file 2.x wrote is read by this engine and written back exactly as 2.x writes it back.
    func testFilesShared2WroteAreRewrittenExactlyAsShared2RewritesThem() async throws {
        XCTAssertNotEqual(Self.sharedLedger, Self.sharedLedgerRewritten, "the captured drift must be part of the golden")
        let directory = try dataDirectory(ledger: Self.sharedLedger, dedup: Self.sharedDedup)
        let ledgerKeys = try await openAndClose(directory)

        XCTAssertEqual(ledgerKeys, 3)
        XCTAssertEqual(try text(directory, "takeover-ledger.json"), Self.sharedLedgerRewritten)
        XCTAssertEqual(try text(directory, "dedup-state.json"), Self.sharedDedup)
        try assertUntouched(directory, ["accounts.json", "sync-state.json"])
    }

    func testTheRewrittenFilesAreStableAcrossFurtherLaunches() async throws {
        let directory = try dataDirectory(ledger: Self.sharedLedgerRewritten, dedup: Self.sharedDedup)
        let ledgerKeys = try await openAndClose(directory)

        XCTAssertEqual(ledgerKeys, 3)
        XCTAssertEqual(try text(directory, "takeover-ledger.json"), Self.sharedLedgerRewritten)
        XCTAssertEqual(try text(directory, "dedup-state.json"), Self.sharedDedup)
        try assertUntouched(directory, ["accounts.json", "sync-state.json"])
    }

    // MARK: - Date <-> i64 milliseconds across the bridge

    /// Values are binary fractions (1/128 s, 1/1024 s) so the arithmetic is exact rather than at the mercy of `0.0005`.
    func testDatesLowerToTheNearestWholeMillisecondOnBothSidesOf1970() {
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSince1970: 1_800_000_000.123)), 1_800_000_000_123)
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSince1970: 1.0 / 128)), 8)
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSince1970: -1.0 / 128)), -8)
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSince1970: -1.0 / 1024)), -1)
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSince1970: -0.0004)), 0)
        XCTAssertEqual(FfiConverterTypeTimestamp.lower(Date(timeIntervalSinceReferenceDate: 0)), 978_307_200_000)
        XCTAssertEqual(try FfiConverterTypeTimestamp.lift(-1), Date(timeIntervalSince1970: -0.001))
        XCTAssertEqual(try FfiConverterTypeTimestamp.lift(1_800_000_000_123), Date(timeIntervalSince1970: 1_800_000_000.123))
    }

    /// Through the native library: the instant the engine receives is the Swift `Date` rounded to the millisecond, and
    /// one it returns is exact, on both sides of 1970.
    func testInstantsCrossTheNativeLibraryAtMillisecondPrecision() {
        XCTAssertEqual(allDayDateOf(instant: Date(timeIntervalSince1970: -0.0004), zone: utc), CalendarDate(year: 1970, month: 1, day: 1))
        XCTAssertEqual(allDayDateOf(instant: Date(timeIntervalSince1970: -0.0006), zone: utc), CalendarDate(year: 1969, month: 12, day: 31))
        XCTAssertEqual(allDayDateOf(instant: Date(timeIntervalSince1970: 86_399.9996), zone: utc), CalendarDate(year: 1970, month: 1, day: 2))
        XCTAssertEqual(allDayDateOf(instant: Date(timeIntervalSince1970: 86_399.9994), zone: utc), CalendarDate(year: 1970, month: 1, day: 1))
        XCTAssertEqual(allDayStartOfDay(date: CalendarDate(year: 2027, month: 1, day: 15), zone: utc),
                       Date(timeIntervalSince1970: 1_799_971_200))
        XCTAssertEqual(allDayStartOfDay(date: CalendarDate(year: 1969, month: 12, day: 31), zone: utc),
                       Date(timeIntervalSince1970: -86_400))
    }

    // MARK: - Helpers

    private func dataDirectory(ledger: String, dedup: String) throws -> URL {
        let directory = FakeEngineHost.temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        for name in ["accounts.json", "sync-state.json"] {
            try FileManager.default.copyItem(at: Self.legacyFixtures.appendingPathComponent(name),
                                             to: directory.appendingPathComponent(name))
        }
        try Data(ledger.utf8).write(to: directory.appendingPathComponent("takeover-ledger.json"))
        try Data(dedup.utf8).write(to: directory.appendingPathComponent("dedup-state.json"))
        return directory
    }

    /// Starts an engine on `directory` with no system calendar, no text model and no commands, waits for it to load the
    /// files, stops it and returns the number of ledger keys it loaded.
    private func openAndClose(_ directory: URL) async throws -> UInt64 {
        let config = EngineConfig(dataDirectory: directory.path, platform: .macos, googleClient: nil, microsoftClient: nil,
                                  timeZone: "Europe/Berlin", icalDaysBack: 3, icalDaysAhead: 7)
        let engine = try ObservedEngine { try Engine(config: config, host: FakeEngineHost.interfaces(), observer: $0) }
        await engine.start()
        let state = try await withThrowingTaskGroup(of: EngineState?.self) { group in
            group.addTask { for await state in engine.states where !state.accounts.isEmpty { return state }; return nil }
            group.addTask { try await Task.sleep(for: .seconds(15)); return nil }
            defer { group.cancelAll() }
            let first = try await group.next()
            return try XCTUnwrap(first ?? nil, "the engine published no state with accounts in 15 s")
        }
        engine.shutdown()
        return state.ledger.keyCount
    }

    private func text(_ directory: URL, _ name: String) throws -> String {
        String(decoding: try Data(contentsOf: directory.appendingPathComponent(name)), as: UTF8.self)
    }

    private func assertUntouched(_ directory: URL, _ names: [String], file: StaticString = #filePath, line: UInt = #line) throws {
        for name in names {
            XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(name)),
                           try Data(contentsOf: Self.legacyFixtures.appendingPathComponent(name)), name, file: file, line: line)
        }
    }
}
