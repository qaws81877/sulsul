import SwiftData
import XCTest

@testable import VoiceInk

final class OrphanAudioCleanupTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrphanAudioCleanupTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("Recordings"),
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testInMemoryFallbackStoreDeletesNoRecordings() async throws {
        let recordings = try makeRecordings(["first.wav", "second.wav"])
        let container = try ModelContainer(
            for: Transcription.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )

        let deleted = try await TranscriptionCleanupWorker(modelContainer: container)
            .cleanupOrphanAudioFiles(in: recordings)

        XCTAssertEqual(deleted, 0)
        XCTAssertEqual(try fileNames(in: recordings), ["first.wav", "second.wav"])
    }

    func testPersistentStoreDeletesOnlyUnreferencedRecordings() async throws {
        let recordings = try makeRecordings(["kept.wav", "orphan.wav"])
        let container = try ModelContainer(
            for: Transcription.self,
            configurations: ModelConfiguration(url: directory.appendingPathComponent("default.store"))
        )
        let context = ModelContext(container)
        context.insert(
            Transcription(
                text: "kept",
                duration: 1,
                audioFileURL: recordings.appendingPathComponent("kept.wav").absoluteString
            )
        )
        try context.save()

        let deleted = try await TranscriptionCleanupWorker(modelContainer: container)
            .cleanupOrphanAudioFiles(in: recordings)

        XCTAssertEqual(deleted, 1)
        XCTAssertEqual(try fileNames(in: recordings), ["kept.wav"])
    }

    private func makeRecordings(_ names: [String]) throws -> URL {
        let recordings = directory.appendingPathComponent("Recordings")
        for name in names {
            try Data("RIFF".utf8).write(to: recordings.appendingPathComponent(name))
        }
        return recordings
    }

    private func fileNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }
}
