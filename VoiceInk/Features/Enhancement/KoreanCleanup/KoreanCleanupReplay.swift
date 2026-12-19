#if DEBUG
    import Foundation
    import os

    /// Times cleanup variants on fixed transcripts without a microphone. Debug builds only, and only
    /// when launched with `SULSUL_CLEANUP_REPLAY=<rounds>` and `SULSUL_CLEANUP_REPLAY_FILE=<jsonl path>`
    /// (each line has an `input` transcript). Every call is a live, billed provider request; the
    /// timings come from the `Cleanup call` log lines that follow each `Replay` line.
    enum KoreanCleanupReplay {
        private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "KoreanCleanup")

        private struct Variant {
            let name: String
            let provider: String?
            let model: String?
            let effort: AnthropicEffort?
        }

        private static let variants = [
            Variant(name: "sonnet-noeffort", provider: nil, model: nil, effort: nil),
            Variant(name: "sonnet-low", provider: nil, model: nil, effort: .low),
            Variant(name: "sonnet-medium", provider: nil, model: nil, effort: .medium),
            Variant(
                name: "haiku", provider: AIProvider.anthropic.rawValue, model: KoreanCleanupModels.anthropic,
                effort: nil),
        ]

        @MainActor
        static func runIfRequested() {
            let environment = ProcessInfo.processInfo.environment
            guard let rounds = Int(environment["SULSUL_CLEANUP_REPLAY"] ?? ""), rounds > 0,
                let path = environment["SULSUL_CLEANUP_REPLAY_FILE"],
                let contents = try? String(contentsOfFile: path, encoding: .utf8)
            else { return }
            let transcripts = contents.split(separator: "\n").compactMap { line in
                (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["input"] as? String
            }
            let credentials = KoreanCleanupCredentials(
                openAI: APIKeyManager.shared.getAPIKey(forProvider: AIProvider.openAI.rawValue),
                anthropic: APIKeyManager.shared.getAPIKey(forProvider: AIProvider.anthropic.rawValue)
            )
            Task {
                for round in 1...rounds {
                    for (index, transcript) in transcripts.enumerated() {
                        // Rotate the order each round so warm-up and drift favor no variant.
                        let offset = (round + index) % variants.count
                        for variant in variants[offset...] + variants[..<offset] {
                            logger.notice(
                                "Replay variant=\(variant.name, privacy: .public) case=\(index, privacy: .public) round=\(round, privacy: .public) inputChars=\(transcript.count, privacy: .public)"
                            )
                            _ = try? await KoreanCleanupClient.clean(
                                transcript: transcript,
                                systemPrompt: KoreanOrganizePrompt.text,
                                credentials: credentials,
                                selectedProvider: variant.provider,
                                selectedModel: variant.model,
                                anthropicEffort: variant.effort,
                                promptId: PromptTemplates.organizePromptId
                            )
                        }
                    }
                }
                logger.notice("Replay finished")
            }
        }
    }
#endif
