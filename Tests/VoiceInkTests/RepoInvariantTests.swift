import XCTest

@testable import VoiceInk

/// Repository rules checked against the source tree, so they hold without anyone reading a doc.
final class RepoInvariantTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    private func swiftFiles(under folder: String) -> [(path: String, text: String)] {
        let base = Self.root.appendingPathComponent(folder)
        guard let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { return [] }
        return walker.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .compactMap { url in
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
                return (String(url.path.dropFirst(Self.root.path.count + 1)), text)
            }
    }

    private func matches(_ pattern: String, in text: String) -> Int {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private func offenders(_ pattern: String, in folders: [String], except: Set<String> = []) -> [String] {
        folders.flatMap { swiftFiles(under: $0) }
            .filter { !except.contains($0.path) && matches(pattern, in: $0.text) > 0 }
            .map(\.path).sorted()
    }

    // MARK: Identity and coexistence with upstream VoiceInk

    func testLoggersUseTheSharedSubsystem() {
        // LogExporter filters on AppIdentity.loggerSubsystem; a literal subsystem drops those logs from exports.
        let literal = "subsystem: \u{22}"
        XCTAssertEqual(offenders(NSRegularExpression.escapedPattern(for: literal), in: ["VoiceInk", "Tests"]), [])
        XCTAssertEqual(AppIdentity.loggerSubsystem, "com.qaws81877.sulsul")
    }

    func testNoUpstreamIdentifiersOrServers() throws {
        let upstream = "prakashjoshipax|tryvoiceink\\.com|polar\\.sh|Beingpax"
        XCTAssertEqual(offenders(upstream, in: ["VoiceInk"]), [])
        let plist = try text("VoiceInk/Info.plist")
        XCTAssertEqual(matches(upstream, in: plist), 0)
        for value in [AppIdentity.bundleIdentifier, AppIdentity.supportDirectoryName, AppIdentity.keychainService,
                      AppIdentity.keychainServiceLocalBuild] {
            XCTAssertTrue(value.hasPrefix("com.qaws81877.sulsul"), value)
        }
    }

    func testURLCacheStaysDisabled() throws {
        XCTAssertTrue(try text("VoiceInk/App/VoiceInk.swift")
            .contains("URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)"))
    }

    // MARK: Updates and signing

    func testSparkleKeyAndFeedArePinnedAndAgree() throws {
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(
            from: Data(try text("VoiceInk/Info.plist").utf8), format: nil) as? [String: Any])
        // Installed apps verify every update against this key and read this feed. Changing either strands them.
        XCTAssertEqual(plist["SUPublicEDKey"] as? String, "00gaKYKlHeOD5LMwzQj+ukNV6499QygSbFfCbqw/iRs=")
        XCTAssertEqual(plist["SUFeedURL"] as? String, AppIdentity.sparkleFeedURL)
        XCTAssertTrue(try text("scripts/release.sh").contains("EXPECTED_FEED_URL=\"\(AppIdentity.sparkleFeedURL)\""))
    }

    func testNoTeamIDOrSigningIdentityInSharedXcconfigs() throws {
        let signing = try text("Signing.xcconfig")
        XCTAssertEqual(matches("^DEVELOPMENT_TEAM =\\s*$", in: signing), 1, "Team ID belongs in Signing.local.xcconfig")
        XCTAssertEqual(matches("^\\s*DEVELOPMENT_TEAM\\s*=", in: signing), 1)
        XCTAssertTrue(signing.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("#include? \"Signing.local.xcconfig\""))
        // -xcconfig settings override the identity make local passes on the command line.
        XCTAssertEqual(matches("^\\s*CODE_SIGN_IDENTITY", in: try text("LocalBuild.xcconfig")), 0)
    }

    func testLocalAgentFilesStayOutOfTheBundle() throws {
        let project = try text("VoiceInk.xcodeproj/project.pbxproj")
        XCTAssertEqual(matches("EXCLUDED_SOURCE_FILE_NAMES = \"AGENTS\\.md CLAUDE\\.md\";", in: project), 2)
    }

    func testLocalOnlyFilesAreNotTracked() throws {
        let git = Process()
        git.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        git.arguments = ["-C", Self.root.path, "ls-files", "--", "CLAUDE.md", "AGENTS.md", "GLOSSARY.md",
                         ":(glob)**/AGENTS.md", ":(glob)**/CLAUDE.md", "docs", ".cursor", "eval/results"]
        let out = Pipe()
        git.standardOutput = out
        git.standardError = Pipe()
        do { try git.run() } catch { throw XCTSkip("git is not available: \(error)") }
        git.waitUntilExit()
        try XCTSkipIf(git.terminationStatus != 0, "not a git checkout")
        let tracked = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(tracked, "", "This repo is public; these files are local only")
    }

    // MARK: Layering and growth

    func testDesignSystemDoesNotReachIntoFeatures() {
        XCTAssertEqual(offenders("\\b(ModeManager|AIService|AIEnhancementService|VoiceInkEngine)\\b|^import SwiftData",
                                 in: ["VoiceInk/DesignSystem"]), [])
    }

    func testProvidersDoNotImportSwiftUI() {
        // OllamaService predates the rule; do not add more.
        XCTAssertEqual(offenders("^import SwiftUI", in: ["VoiceInk/Infrastructure/Providers"],
                                 except: ["VoiceInk/Infrastructure/Providers/Enhancement/Ollama/OllamaService.swift"]), [])
    }

    func testNoObservableMacro() {
        XCTAssertEqual(offenders("@Observable\\b", in: ["VoiceInk"]), [], "State uses ObservableObject + @Published")
    }

    func testRawColorsInFeaturesDoNotGrow() {
        // Use or add an AppTheme token instead. Lower this ceiling when you remove one.
        let count = swiftFiles(under: "VoiceInk/Features").map { matches("(?<![\\w.])Color\\(", in: $0.text) }.reduce(0, +)
        XCTAssertLessThanOrEqual(count, 51)
    }

    func testVoiceInkEngineDoesNotGrow() throws {
        // Add a VoiceInkEngine+<Topic>.swift extension instead.
        let lines = try text("VoiceInk/Features/Recording/Workflows/VoiceInkEngine.swift").split(separator: "\n", omittingEmptySubsequences: false).count
        XCTAssertLessThanOrEqual(lines, 839)
    }

    // MARK: Localization catalog

    func testStringCatalogKeepsScriptFormatAndLanguages() throws {
        let raw = try text("VoiceInk/Localizable.xcstrings")
        // The catalog is written with json.dumps(indent=2, ensure_ascii=False, separators=(',', ' : ')).
        XCTAssertEqual(matches("^\\s*\"(?:[^\"\\\\]|\\\\.)*\": ", in: raw), 0, "keys must use ' : ' separators")
        XCTAssertEqual(matches("\\t", in: raw), 0)
        XCTAssertTrue(raw.hasSuffix("}\n"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        let languages: Set<String> = ["de", "fr", "zh-Hans", "ko"]
        let incomplete = strings.filter { _, entry in
            guard let localizations = entry["localizations"] as? [String: Any] else { return false }
            return !languages.isSubset(of: Set(localizations.keys))
        }
        // New keys carry en (source), de, fr, zh-Hans and ko. Lower this ceiling when you complete one.
        XCTAssertLessThanOrEqual(incomplete.count, 18, incomplete.keys.sorted().joined(separator: ", "))
    }

    func testLiteralTextAndButtonKeysHaveKorean() throws {
        let catalog = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(text("VoiceInk/Localizable.xcstrings").utf8)) as? [String: Any]
        )
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        let regex = try NSRegularExpression(pattern: #"\b(?:Text|Button)\("((?:[^"\\]|\\.)*)""#)
        var missing: [String] = []
        for file in swiftFiles(under: "VoiceInk") {
            let source = file.text as NSString
            for match in regex.matches(in: file.text, range: NSRange(location: 0, length: source.length)) {
                let literal = source.substring(with: match.range(at: 1))
                guard !literal.contains("\\("), !literal.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                let key = literal
                    .replacingOccurrences(of: #"\""#, with: "\"")
                    .replacingOccurrences(of: #"\n"#, with: "\n")
                    .replacingOccurrences(of: #"\\"#, with: "\\")
                if (strings[key]?["localizations"] as? [String: Any])?["ko"] == nil {
                    missing.append("\(file.path): \(key)")
                }
            }
        }
        XCTAssertEqual(missing, [])
    }
}
