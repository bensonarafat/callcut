import SwiftUI
import CallcutAIDirector
import CallcutDesignSystem

struct ProviderSettingsView: View {
    @Binding var config: AIDirectorConfiguration
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("AI Director Provider")
                        .font(.title3.bold())
                    Text("Callcut is provider-agnostic. Switch models or point to your own proxy anytime.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Form {
                Picker("Provider", selection: $config.provider) {
                    ForEach(AIProviderKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .onChange(of: config.provider) { _, newValue in
                    config.fastModel = newValue.defaultFastModel
                    config.deepModel = newValue.defaultDeepModel
                }

                if config.provider != .localOffline {
                    SecureField("API Key", text: $config.apiKey)
                        .textFieldStyle(.roundedBorder)

                    TextField(
                        "Custom Base URL (optional — e.g. OpenRouter / Ollama / Worker)",
                        text: Binding(
                            get: { config.baseURLString ?? "" },
                            set: { config.baseURLString = $0.isEmpty ? nil : $0 }
                        )
                    )
                    .textFieldStyle(.roundedBorder)

                    TextField("Fast Model (Live Voice Director)", text: $config.fastModel)
                        .textFieldStyle(.roundedBorder)

                    TextField("Deep Model (Full-Video Polish)", text: $config.deepModel)
                        .textFieldStyle(.roundedBorder)
                } else {
                    Text("Local Offline mode runs Callcut's deterministic director on-device with zero API cost—ideal for testing voice/text commands immediately.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .padding(20)
        .frame(width: 490, height: 340)
    }
}
