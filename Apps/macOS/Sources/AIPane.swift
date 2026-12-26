import SwiftUI

/// Everything about AI: whether duplicates are judged by a model, which one, and what it learned.
struct AIPane: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var model: AppModel
    @ObservedObject var navigation: SettingsNavigation
    let onForgetCorrections: () -> Void
    var remoteInference: RemoteInferenceModel? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("TimeTug merges copies of the same meeting by rules. A model can judge the cases the rules cannot.")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.bottom, 12)
                Text("Duplicate meetings").font(.subheadline.weight(.medium))
                    .padding(.horizontal, 4).padding(.bottom, 6)
                duplicatesControl
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
            }
            .padding(16)
        }
    }

    private var duplicatesControl: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(SettingsText.dedupInference)
                BetaBadge().help(Self.inferenceExplanation)
                Spacer(minLength: 0)
                Toggle("", isOn: $settings.inferenceEnabled)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .accessibilityLabel(SettingsText.dedupInference)
            }
            .help(Self.inferenceExplanation)
            if settings.inferenceEnabled {
                if let remote = remoteInference {
                    RemoteInferenceChoice(model: remote) { onThisMac }
                } else {
                    onThisMac
                }
                Button("Forget learned corrections", action: onForgetCorrections)
                    .buttonStyle(.link).font(.footnote)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .settingsHighlight("dedup-inference", navigation: navigation)
    }

    @ViewBuilder
    private var onThisMac: some View {
        if let status = InferenceStatusText.make(model.inferenceStatus, modelAvailability: model.localModelAvailability) {
            Text(status).font(.footnote).foregroundStyle(.secondary)
        }
        Text(Self.inferenceExplanation).font(.footnote).foregroundStyle(.secondary)
    }

    static let inferenceExplanation = "When this is on, Apple Intelligence will attempt to merge events that may have different start times and descriptions if they seem similar. It runs on your Mac and nothing leaves it."
}
