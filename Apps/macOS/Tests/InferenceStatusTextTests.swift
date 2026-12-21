import TimeTugKit
import XCTest
@testable import TimeTug

final class InferenceStatusTextTests: XCTestCase {
    func testOffShowsNothing() {
        XCTAssertNil(InferenceStatusText.make(.disabled))
    }

    func testActiveNamesTheEngine() {
        let engine = EngineInfo(id: "apple-intelligence", displayName: "Apple Intelligence", isOnDevice: true)
        XCTAssertEqual(InferenceStatusText.make(.active(engine)), "Using Apple Intelligence.")
    }

    func testEveryFallbackSaysRulesOnly() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not eligible"), .notOnDevice] {
            XCTAssertTrue(InferenceStatusText.make(status)?.contains("rules only") == true, "\(status)")
        }
        XCTAssertTrue(InferenceStatusText.make(.unavailable(reason: "not eligible"))?.contains("not eligible") == true)
    }

    /// Availability is read when the engine is built (the engine is not rebuilt when it changes), so a status that
    /// reports the model as missing must tell the user that a relaunch is what picks up a change.
    func testAStatusThatCouldRecoverSaysARelaunchIsNeeded() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not ready")] {
            XCTAssertTrue(InferenceStatusText.make(status)?.contains("Relaunch TimeTug") == true, "\(status)")
        }
    }

    func testAStatusThatARelaunchCannotChangeDoesNotAskForOne() {
        XCTAssertFalse(InferenceStatusText.make(.notOnDevice)?.contains("Relaunch") == true)
        XCTAssertNil(InferenceStatusText.make(.disabled))
    }
}
