import os

/// Marks points on the hotkey-release-to-paste path so the gaps that `SessionMetric` does not
/// record can be read from the unified log: `log show --predicate 'category == "DictationLatency"'`.
enum DictationLatency {
    private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "DictationLatency")

    static func mark(_ point: String) {
        logger.notice("mark=\(point, privacy: .public)")
    }
}
