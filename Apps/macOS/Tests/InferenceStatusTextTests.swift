import TimeTugKit
import XCTest
@testable import TimeTug

final class InferenceStatusTextTests: XCTestCase {
    func testOffShowsNothing() {
        XCTAssertNil(InferenceStatusText.make(.disabled, modelAvailability: .mayRecover))
    }

    func testActiveNamesTheEngine() {
        let engine = EngineInfo(id: "apple-intelligence", displayName: "Apple Intelligence", isOnDevice: true)
        XCTAssertEqual(InferenceStatusText.make(.active(engine), modelAvailability: .available), "Using Apple Intelligence.")
    }

    func testEveryFallbackSaysRulesOnly() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not eligible"), .notOnDevice] {
            XCTAssertTrue(InferenceStatusText.make(status, modelAvailability: .mayRecover)?.contains("rules only") == true, "\(status)")
        }
        XCTAssertTrue(InferenceStatusText.make(.unavailable(reason: "not eligible"), modelAvailability: .mayRecover)?.contains("not eligible") == true)
    }

    /// The engine is told about availability changes while it runs, so a status that reports the model as missing must
    /// not ask for a relaunch.
    func testAStatusThatCouldRecoverNeverAsksForARelaunch() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not ready")] {
            let text = InferenceStatusText.make(status, modelAvailability: .mayRecover)
            XCTAssertTrue(text?.contains("rules only") == true, "\(status)")
            XCTAssertFalse(text?.contains("Relaunch") == true, "\(status)")
        }
    }

    func testAMacThatCannotRunTheModelSaysSoPlainlyAndGivesNoRelaunchAdvice() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not eligible")] {
            let text = InferenceStatusText.make(status, modelAvailability: .unsupported)
            XCTAssertEqual(
                text?.hasPrefix("This Mac can't run the on-device model. Using rules only."), true, "\(status): \(text ?? "nil")")
            XCTAssertFalse(text?.contains("Relaunch") == true, "\(status)")
        }
    }

    func testAModelThatMayBecomeAvailableSaysItNeedsNoRelaunch() {
        XCTAssertEqual(
            InferenceStatusText.make(.noEngine, modelAvailability: .mayRecover),
            "The on-device model isn't ready on this Mac. Using rules only until it is; no relaunch needed.")
        XCTAssertEqual(
            InferenceStatusText.make(.unavailable(reason: "not ready"), modelAvailability: .mayRecover),
            "The on-device model isn't available (not ready). Using rules only until it is; no relaunch needed.")
    }
}
