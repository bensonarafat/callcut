import SwiftUI
import CallcutAIDirector
import CallcutVideoGen
import CallcutDesignSystem

struct ProviderSettingsView: View {
    @Binding var config: AIDirectorConfiguration
    @Binding var videoGenConfig: VideoGenConfiguration
    @Environment(\.dismiss) private var dismiss

    enum SettingsTab: String, CaseIterable, Identifiable {
        case videoGen = "Video & ElevenLabs"
        case director = "AI Director (LLM)"
        var id: String { rawValue }
    }

    @State private var activeTab: SettingsTab = .videoGen

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Callcut AI & ElevenLabs Settings")
                        .font(.title3.bold())
                    Text("Unified ElevenLabs backbone for Seedance 2.5 / 2.0, Scribe STT, Voice Lock & SFX.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Picker("", selection: $activeTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if activeTab == .videoGen {
                videoGenForm
            } else {
                aiDirectorForm
            }
        }
        .padding(20)
        .frame(width: 530, height: 420)
    }

    private var videoGenForm: some View {
        Form {
            Section("Seedance Video & SFX Engine") {
                Picker("Backend Mode", selection: $videoGenConfig.backend) {
                    ForEach(VideoGenBackendMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                switch videoGenConfig.backend {
                case .mockLocal:
                    Text("Local Preview synthesizes playable reference-driven videos and ambient SFX offline with zero ElevenLabs credit spend—ideal for building & testing shots before switching to live ElevenLabs.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                case .elevenLabsBYOK:
                    SecureField("ElevenLabs API Key (xi-api-key)", text: $videoGenConfig.elevenLabsApiKey)
                        .textFieldStyle(.roundedBorder)

                    TextField("ElevenLabs Base URL", text: $videoGenConfig.elevenLabsBaseURLString)
                        .textFieldStyle(.roundedBorder)

                    TextField("Default Voice ID (optional — Voice Lock)", text: $videoGenConfig.defaultElevenLabsVoiceId)
                        .textFieldStyle(.roundedBorder)

                    Text("BYOK bills directly to your commercial ElevenLabs credit pool (0 Callcut app credits). Requires an ElevenLabs Pro+ key with Flows / Seedance access.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                case .callcutProxy:
                    TextField("Callcut Worker Proxy URL", text: $videoGenConfig.proxyBaseURLString)
                        .textFieldStyle(.roundedBorder)

                    SecureField("User Auth Token (optional)", text: $videoGenConfig.proxyAuthToken)
                        .textFieldStyle(.roundedBorder)

                    TextField("Default Voice ID (optional)", text: $videoGenConfig.defaultElevenLabsVoiceId)
                        .textFieldStyle(.roundedBorder)

                    Text("Routes Seedance 2.0 Free / 2.5 Free & Pro jobs through your Cloudflare Worker with R2 reference uploads, D1 credit ledger, and automatic refund-on-failure.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Transcription Engine") {
                Picker("Speech-to-Text", selection: $videoGenConfig.transcriptionBackend) {
                    ForEach(TranscriptionBackendPreference.allCases) { pref in
                        Text(pref.displayName).tag(pref)
                    }
                }
                if videoGenConfig.transcriptionBackend == .elevenLabsScribe && videoGenConfig.elevenLabsApiKey.isEmpty {
                    Text("Add an ElevenLabs API key above (or in BYOK mode) to enable Scribe v2; otherwise Callcut falls back cleanly to Apple On-Device Speech.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var aiDirectorForm: some View {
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
                Text("Local Offline mode runs Callcut's deterministic director on-device with zero API cost—ideal for testing voice/text edits and Shot Plans immediately.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
