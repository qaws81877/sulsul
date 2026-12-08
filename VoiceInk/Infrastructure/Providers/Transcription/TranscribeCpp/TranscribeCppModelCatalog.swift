import Foundation

struct TranscribeCppModelArtifact: Sendable {
    let modelName: String
    let fileName: String
    let repository: String
    let repositoryRevision: String
    let expectedFileSize: Int64
    let expectedSHA256: String
    let architectureHint: String?
    let enablesInverseTextNormalization: Bool

    var downloadURL: URL {
        URL(
            string: "https://huggingface.co/\(repository)/resolve/\(repositoryRevision)/\(fileName)"
        )!
    }

    var modelDirectory: URL {
        Self.applicationSupportDirectory
            .appendingPathComponent("TranscribeCpp", isDirectory: true)
            .appendingPathComponent(modelName, isDirectory: true)
    }

    var modelFileURL: URL {
        modelDirectory.appendingPathComponent(fileName, isDirectory: false)
    }

    var checksumFileURL: URL {
        modelDirectory.appendingPathComponent(".\(fileName).sha256", isDirectory: false)
    }

    var installedModelFileURL: URL? {
        modelFileIsValid(in: modelDirectory) ? modelFileURL : nil
    }

    func modelFileIsValid(in directory: URL) -> Bool {
        let fileURL = directory.appendingPathComponent(fileName, isDirectory: false)
        let checksumURL = directory.appendingPathComponent(".\(fileName).sha256", isDirectory: false)

        guard
            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
            values.isRegularFile == true,
            let size = values.fileSize,
            Int64(size) == expectedFileSize
        else {
            return false
        }

        let installedChecksum = try? String(contentsOf: checksumURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return installedChecksum == expectedSHA256
    }

    func removeInstalledFiles() {
        try? FileManager.default.removeItem(at: modelDirectory)
    }

    private static var applicationSupportDirectory: URL {
        AppIdentity.applicationSupportDirectory()
    }
}

enum TranscribeCppModelCatalog {
    static let cohereTranscribe = TranscribeCppModelArtifact(
        modelName: "cohere-transcribe",
        fileName: "cohere-transcribe-03-2026-Q4_K_M.gguf",
        repository: "handy-computer/cohere-transcribe-03-2026-gguf",
        repositoryRevision: "dfa4adebb64f3076b7b6b90b721275cc069cb421",
        expectedFileSize: 1_558_162_944,
        expectedSHA256: "0ea56826d8bd5d74b7143a4a04e022dc1bb75452cfae49d98b6acb0c1d16a1fb",
        architectureHint: "cohere",
        enablesInverseTextNormalization: false
    )

    static let cohereTranscribe2 = TranscribeCppModelArtifact(
        modelName: "cohere-transcribe-2.0",
        fileName: "cohere-transcribe-2.0-Q4_K_M.gguf",
        repository: "handy-computer/cohere-transcribe-2.0-gguf",
        repositoryRevision: "c5ee570b152bafdede71a08da15a10526d889209",
        expectedFileSize: 1_404_711_296,
        expectedSHA256: "27ce7f9d9a69bf00353e8d69a17a4a79f070fad993a3e836ab76514589da8890",
        architectureHint: "cohere_v2",
        enablesInverseTextNormalization: false
    )

    static let cohereTranscribe2Nano = TranscribeCppModelArtifact(
        modelName: "cohere-transcribe-2.0-nano",
        fileName: "cohere-transcribe-2.0-nano-Q8_0.gguf",
        repository: "handy-computer/cohere-transcribe-2.0-nano-gguf",
        repositoryRevision: "e964315c3683c5c767418452ccce0819f455ac11",
        expectedFileSize: 527_797_280,
        expectedSHA256: "2afb16bce03e75f2c25aefc3dbc0eaba8734a98a6ddb3bba50147d6b6fcbcd89",
        architectureHint: "cohere_v2",
        enablesInverseTextNormalization: false
    )

    static let senseVoiceSmall = TranscribeCppModelArtifact(
        modelName: "sensevoice-small",
        fileName: "SenseVoiceSmall-Q8_0.gguf",
        repository: "handy-computer/SenseVoiceSmall-gguf",
        repositoryRevision: "4a08b8e900b38a977e32eb08d5d0697d6e72ba04",
        expectedFileSize: 252_684_608,
        expectedSHA256: "6c759ee4c9748c9b3f7a5a60ca74f0f7e685fb9d45d1378fce7cfd62f59adf29",
        architectureHint: "sensevoice",
        enablesInverseTextNormalization: true
    )

    private static let artifactsByModelName = [
        cohereTranscribe.modelName: cohereTranscribe,
        cohereTranscribe2.modelName: cohereTranscribe2,
        cohereTranscribe2Nano.modelName: cohereTranscribe2Nano,
        senseVoiceSmall.modelName: senseVoiceSmall,
    ]

    static func artifact(for modelName: String) -> TranscribeCppModelArtifact? {
        artifactsByModelName[modelName]
    }
}
