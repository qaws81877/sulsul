import XCTest

@testable import VoiceInk

/// Values stored on users' machines. Renaming or reordering any of them loses or misreads their data.
final class PersistedContractTests: XCTestCase {
    func testAIProviderRawValues() {
        XCTAssertEqual(AIProvider.allCases.map(\.rawValue), [
            "Cerebras", "Groq", "Gemini", "Anthropic", "OpenAI", "OpenRouter", "Mistral", "ElevenLabs", "Deepgram",
            "Soniox", "Speechmatics", "AssemblyAI", "Ollama", "Local CLI", "Custom",
        ])
    }

    func testModelProviderRawValuesAndLegacyNames() throws {
        XCTAssertEqual(ModelProvider.allCases.map(\.rawValue), [
            "Whisper", "Parakeet", "TranscribeCpp", "Groq", "ElevenLabs", "Deepgram", "Mistral", "Gemini", "Soniox",
            "Speechmatics", "AssemblyAI", "xAI", "Cartesia", "OpenRouter", "Custom", "Native Apple",
        ])
        let legacy = try JSONDecoder().decode([ModelProvider].self, from: Data(#"["Local","Cohere"]"#.utf8))
        XCTAssertEqual(legacy, [.whisper, .transcribeCpp])
    }

    func testModeAndOnboardingRawValues() {
        XCTAssertEqual(ModeOutputMode.allCases.map(\.rawValue), ["paste", "respond", "customCommand"])
        XCTAssertEqual(OnboardingStage.allCases.map(\.rawValue),
                       ["permissions", "microphone", "model", "api", "experience", "contextAwareness", "trust"])
        XCTAssertEqual(AnthropicEffort.allCases.map(\.rawValue), ["low", "medium", "high", "xhigh", "max"])
    }

    func testStockDictationModeKeepsItsID() {
        let id = "10000000-0000-0000-0000-000000000001"
        XCTAssertEqual(KoreanCleanupAdoption.dictationModeID.uuidString, id)
        XCTAssertEqual(StarterModeCatalog.templates.first { $0.kind == .clean }?.id.uuidString, id)
    }

    func testSchemaKeepsItsModelOrder() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("VoiceInk/App/VoiceInk.swift"),
            encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "let schema = Schema(["))
        let end = try XCTUnwrap(source.range(of: "])", range: start.upperBound..<source.endIndex))
        let models = source[start.upperBound..<end.lowerBound]
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        // Append new models at the end; never reorder.
        XCTAssertEqual(Array(models.prefix(4)),
                       ["Transcription.self", "VocabularyWord.self", "WordReplacement.self", "SessionMetric.self"])
    }

    func testCleanupDefaultsAreSelectableModels() {
        XCTAssertTrue(AIProvider.openAI.availableModels.contains(KoreanCleanupModels.openAI))
        XCTAssertTrue(AIProvider.anthropic.availableModels.contains(KoreanCleanupModels.anthropic))
    }

    func testEveryOnboardingKeyIsReset() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("VoiceInk/Features/Onboarding/State/OnboardingCoordinator.swift"),
            encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "enum OnboardingStorageKeys {"))
        let body = source[start.upperBound...].prefix { $0 != "}" }
        let regex = try NSRegularExpression(pattern: #"static let \w+ = "([^"]+)""#)
        let text = String(body)
        let keys = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
        XCTAssertFalse(keys.isEmpty)
        // "Reset onboarding" clears only onboardingKeys; a key missing there survives the reset.
        XCTAssertEqual(Set(keys).subtracting(OnboardingStorageKeys.onboardingKeys), [])
    }

    // MARK: ModeConfig is stored as JSON in UserDefaults and in backups.

    private func fullyPopulatedMode() -> ModeConfig {
        ModeConfig(
            name: "All fields", appConfigs: [], urlConfigs: [], triggerGroups: [], triggerWords: ["x"],
            isAIEnhancementEnabled: true, selectedPrompt: "p", selectedTranscriptionModelName: "m",
            selectedLanguage: "ko", selectedAIProvider: "OpenAI", selectedAIModel: "gpt-6-luna",
            anthropicEffort: .medium, customCommand: ModeCustomCommand(command: "cat"))
    }

    func testEveryStoredModeFieldIsEncoded() throws {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(fullyPopulatedMode())) as? [String: Any])
        let fields = Mirror(reflecting: fullyPopulatedMode()).children.compactMap(\.label)
        // A new field must be encoded; if it is optional, give it a value in fullyPopulatedMode().
        XCTAssertEqual(Set(fields).subtracting(object.keys), [])
    }

    func testModesSavedBeforeAnyOptionalFieldExistedStillLoad() throws {
        let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(fullyPopulatedMode())) as? [String: Any])
        // Only these were required when modes were first stored. Every later field needs a decode default.
        let required: Set<String> = ["id", "name", "isAIEnhancementEnabled"]
        for key in encoded.keys where !required.contains(key) {
            var older = encoded
            older.removeValue(forKey: key)
            XCTAssertNoThrow(try JSONDecoder().decode(ModeConfig.self, from: JSONSerialization.data(withJSONObject: older)),
                             "a mode stored without \(key) no longer loads")
        }
        let minimal = encoded.filter { required.contains($0.key) }
        XCTAssertNoThrow(try JSONDecoder().decode(ModeConfig.self, from: JSONSerialization.data(withJSONObject: minimal)))
    }
}
