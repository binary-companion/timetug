#if canImport(FoundationModels)
import Foundation
import FoundationModels

/// Apple's on-device system model as a `LocalDecisionModel`: one fresh session per request, temperature 0, the answer
/// constrained by a runtime schema built from the caller's choice ids. It uses `SystemLanguageModel.default` only, which
/// runs on the device; there is no cloud or other model path here. Never called from CI.
@available(macOS 26.0, *)
struct AppleDecisionModel: LocalDecisionModel {
    private static let answerKey = "answer"

    var isAvailable: Bool { Self.isAvailable(SystemLanguageModel.default.availability) }

    var availability: LocalModelAvailability { Self.availability(SystemLanguageModel.default.availability) }

    /// A device that is not eligible can never run the model; every other reason (Apple Intelligence off, model still
    /// downloading, anything a later SDK adds) is one the user could change.
    static func availability(_ availability: SystemLanguageModel.Availability) -> LocalModelAvailability {
        switch availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .unsupported
        case .unavailable: .mayRecover
        }
    }

    /// The energy-saver case does not exist on the Mac; every unavailable reason is simply unavailable.
    static func isAvailable(_ availability: SystemLanguageModel.Availability) -> Bool {
        switch availability {
        case .available: true
        case .unavailable: false
        }
    }

    /// `{ "answer": <one of choiceIDs> }`, built at runtime so the model can only answer with an id the caller offered.
    static func schema(choiceIDs: [String]) throws -> GenerationSchema {
        guard !choiceIDs.isEmpty else { throw DecisionModelError.noChoices }
        let choice = DynamicGenerationSchema(name: "Choice", anyOf: choiceIDs)
        let root = DynamicGenerationSchema(
            name: "Decision", properties: [DynamicGenerationSchema.Property(name: answerKey, schema: choice)])
        return try GenerationSchema(root: root, dependencies: [])
    }

    func generate(instructions: String, prompt: String, choiceIDs: [String]) async throws -> String {
        let schema = try Self.schema(choiceIDs: choiceIDs)
        let session = LanguageModelSession(model: .default, instructions: instructions)
        let response = try await session.respond(to: prompt, schema: schema, options: GenerationOptions(temperature: 0))
        // Returned exactly as generated: the provider and the engine check membership, nothing is trimmed here.
        return try response.content.value(String.self, forProperty: Self.answerKey)
    }
}

enum DecisionModelError: Error { case noChoices }
#endif
