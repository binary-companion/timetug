import AppleIntelligenceInference
import TimeTugKit

/// Words for the state of the on-device duplicate finder. nil means show nothing.
enum InferenceStatusText {
    static func make(_ status: InferenceStatus, modelAvailability: LocalModelAvailability) -> String? {
        // A Mac that can never run the model gets no relaunch advice: there is nothing to turn on.
        if modelAvailability == .unsupported {
            switch status {
            case .noEngine, .unavailable: return "This Mac can't run the on-device model. Using rules only."
            default: break
            }
        }
        return switch status {
        case .disabled: nil
        // The engine reads the model's availability once, when it is built, and is not rebuilt when it changes
        // (docs/architecture.md): turning Apple Intelligence on, or the model finishing its download, only counts after
        // a relaunch. Say so, so a status that looks stale is not mistaken for a fault.
        case .noEngine: "The on-device model isn't ready on this Mac. Using rules only. Relaunch TimeTug after turning on Apple Intelligence."
        case .unavailable(let reason):
            "The on-device model isn't available (\(reason)). Using rules only. Relaunch TimeTug once it is ready."
        case .notOnDevice: "That engine doesn't run on your device, so it isn't used. Using rules only."
        case .active(let engine): "Using \(engine.displayName)."
        // A status a later engine version adds says nothing here until the app learns its words.
        @unknown default: nil
        }
    }
}
