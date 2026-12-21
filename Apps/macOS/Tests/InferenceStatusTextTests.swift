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

    /// Availability is read when the engine is built (the engine is not rebuilt when it changes), so a status that
    /// reports the model as missing must tell the user that a relaunch is what picks up a change.
    func testAStatusThatCouldRecoverSaysARelaunchIsNeeded() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not ready")] {
            XCTAssertTrue(InferenceStatusText.make(status, modelAvailability: .mayRecover)?.contains("Relaunch TimeTug") == true, "\(status)")
        }
    }

    func testAStatusThatARelaunchCannotChangeDoesNotAskForOne() {
        XCTAssertFalse(InferenceStatusText.make(.notOnDevice, modelAvailability: .mayRecover)?.contains("Relaunch") == true)
        XCTAssertNil(InferenceStatusText.make(.disabled, modelAvailability: .mayRecover))
    }

    func testAMacThatCannotRunTheModelSaysSoPlainlyAndGivesNoRelaunchAdvice() {
        for status in [InferenceStatus.noEngine, .unavailable(reason: "not eligible")] {
            let text = InferenceStatusText.make(status, modelAvailability: .unsupported)
            XCTAssertEqual(
                text?.hasPrefix("This Mac can't run the on-device model. Using rules only."), true, "\(status): \(text ?? "nil")")
            XCTAssertFalse(text?.contains("Relaunch") == true, "\(status)")
        }
    }

    func testAModelThatMayBecomeAvailableKeepsTheRelaunchAdvice() {
        XCTAssertEqual(
            InferenceStatusText.make(.noEngine, modelAvailability: .mayRecover),
            "The on-device model isn't ready on this Mac. Using rules only. Relaunch TimeTug after turning on Apple Intelligence.")
        XCTAssertEqual(
            InferenceStatusText.make(.unavailable(reason: "not ready"), modelAvailability: .mayRecover),
            "The on-device model isn't available (not ready). Using rules only. Relaunch TimeTug once it is ready.")
    }
}
