import SwiftUI

/// Where the duplicate finder runs, and for an external service its consent, key, model and connection test.
struct RemoteInferenceSection: View {
    @ObservedObject var model: RemoteInferenceModel
    @State private var keyDraft = ""
    @State private var modelDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Use", selection: Binding(get: { model.choice }, set: { model.choose($0) })) {
                Text("This Mac").tag(RemoteProviderKind?.none)
                ForEach(RemoteProviderKind.allCases) { Text($0.displayName).tag(RemoteProviderKind?.some($0)) }
            }
            .fixedSize()
            if let kind = model.choice { service(kind) }
        }
        .task { await model.refresh() }
        .onAppear { modelDraft = model.modelName }
        .onChange(of: model.choice) { _ in
            keyDraft = ""
            modelDraft = model.modelName
        }
    }

    @ViewBuilder
    private func service(_ kind: RemoteProviderKind) -> some View {
        Text(RemoteInferenceText.explanation(kind)).font(.footnote).foregroundStyle(.secondary)
        Toggle(RemoteInferenceText.consentLabel(kind),
               isOn: Binding(get: { model.consented }, set: { model.setConsent($0) }))
        HStack {
            SecureField(model.hasKey ? "A key is saved" : "API key", text: $keyDraft)
                .onSubmit(saveKey)
            Button("Save", action: saveKey).disabled(keyDraft.isEmpty)
            if model.hasKey { Button("Remove") { Task { await model.removeKey() } } }
        }
        HStack {
            Text("Model")
            TextField(kind.defaultModel, text: $modelDraft)
                .onSubmit { model.setModel(modelDraft) }
        }
        HStack {
            Button("Test connection") {
                model.setModel(modelDraft)
                Task { await model.testConnection() }
            }
            .disabled(model.isTesting || !model.consented || !model.hasKey)
            if model.isTesting { ProgressView().controlSize(.small) }
        }
        if let message = model.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        if !model.consented || !model.hasKey {
            Text("Using rules only until sending is on and a key is saved.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func saveKey() {
        let key = keyDraft
        keyDraft = ""
        Task { await model.saveKey(key) }
    }
}

/// The picker, and below it whatever describes the chosen finder.
struct RemoteInferenceChoice<OnThisMac: View>: View {
    @ObservedObject var model: RemoteInferenceModel
    @ViewBuilder let onThisMac: () -> OnThisMac

    var body: some View {
        RemoteInferenceSection(model: model)
        if model.choice == nil { onThisMac() }
    }
}
