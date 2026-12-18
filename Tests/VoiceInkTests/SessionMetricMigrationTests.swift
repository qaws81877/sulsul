import SwiftData
import XCTest
@testable import VoiceInk

final class SessionMetricMigrationTests: XCTestCase {
    private let completionKey = "HasCompletedStatsMigration"

    @MainActor
    func testStatsMigrationCountsOnlyDictations() async throws {
        let previous = UserDefaults.standard.object(forKey: completionKey)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: completionKey)
            } else {
                UserDefaults.standard.removeObject(forKey: completionKey)
            }
        }
        UserDefaults.standard.removeObject(forKey: completionKey)

        let container = try ModelContainer(
            for: Transcription.self, SessionMetric.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let recordings = "file:///tmp/Recordings/"
        let dictation = Transcription(
            text: "dictated", duration: 2, audioFileURL: recordings + "A1.wav", transcriptionStatus: .completed)
        let imported = Transcription(
            text: "imported", duration: 2, audioFileURL: recordings + "transcribed_B2.wav",
            transcriptionStatus: .completed)
        let retranscribed = Transcription(
            text: "retranscribed", duration: 2, audioFileURL: recordings + "retranscribed_C3.wav",
            transcriptionStatus: .completed)
        let typedChat = Transcription(text: "typed", duration: 0, transcriptionStatus: .completed)
        for transcription in [dictation, imported, retranscribed, typedChat] {
            container.mainContext.insert(transcription)
        }
        try container.mainContext.save()

        let task = try XCTUnwrap(SessionMetricMigrationService.shared.runStatsMigrationIfNeeded(modelContainer: container))
        await task.value

        let metrics = try ModelContext(container).fetch(FetchDescriptor<SessionMetric>())
        XCTAssertEqual(metrics.map(\.transcriptionId), [dictation.id])
    }
}
