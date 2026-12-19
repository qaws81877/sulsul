import Foundation
import os

/// Streams a Korean cleanup call.
/// Verbatim Default cleanup tries OpenAI `gpt-6-luna`, then Anthropic `claude-haiku-5-5`.
/// Untouched Organize tries Anthropic `claude-sonnet-5-5` (adaptive thinking, low effort),
/// then OpenAI `gpt-6-luna`. A mode that picked its own model keeps that provider order.
/// The fallback gets its own budget, at least `KoreanCleanupBudget.fallbackMinimum`, without
/// the two calls together passing `overallCap`. If no provider produces complete text,
/// this throws so the caller pastes the raw transcript with a warning; a cancelled task throws
/// `CancellationError` without falling back.
enum KoreanCleanupClient {
    private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "KoreanCleanup")

    static func clean(
        transcript: String,
        systemPrompt: String,
        credentials: KoreanCleanupCredentials,
        selectedProvider: String? = nil,
        selectedModel: String? = nil,
        anthropicEffort: AnthropicEffort? = nil,
        promptId: UUID? = nil
    ) async throws -> String {
        let keys = credentials.keys
        let models = KoreanCleanupPolicy.models(
            selectedProvider: selectedProvider,
            selectedModel: selectedModel,
            anthropicEffort: anthropicEffort,
            promptId: promptId
        )
        let budget = KoreanCleanupBudget.forTranscript(
            transcript,
            anthropicEffort: KoreanCleanupBudget.anthropicEffort(
                model: models.anthropic,
                selected: models.anthropicEffort
            )
        )
        switch KoreanCleanupPolicy.route(
            keys: keys,
            selectedProvider: selectedProvider,
            selectedModel: selectedModel,
            promptId: promptId
        ) {
        case .pasteTranscript:
            throw KoreanCleanupFallbackReason.requestFailed
        case .anthropicOnly:
            guard let apiKey = credentials.anthropicToken else {
                throw KoreanCleanupFallbackReason.requestFailed
            }
            return try await anthropicOrThrow(
                transcript: transcript,
                systemPrompt: systemPrompt,
                apiKey: apiKey,
                budget: budget,
                models: models
            )
        case .openAIThenAnthropic:
            guard let apiKey = credentials.openAIToken else {
                throw KoreanCleanupFallbackReason.requestFailed
            }
            let clock = ContinuousClock()
            let started = clock.now
            let openAI = await completeOpenAI(
                transcript: transcript,
                systemPrompt: systemPrompt,
                apiKey: apiKey,
                budget: budget,
                models: models
            )
            switch openAI {
            case .success(let text):
                return text
            case .failure(let reason):
                try Task.checkCancellation()
                logger.error(
                    "OpenAI cleanup fell back reason=\(String(describing: reason), privacy: .public)"
                )
                guard KoreanCleanupPolicy.shouldFallBackToAnthropic(reason, hasAnthropicKey: keys.anthropic),
                    let anthropicKey = credentials.anthropicToken
                else {
                    throw reason
                }
                let openAIElapsed = seconds(from: started.duration(to: clock.now))
                guard let remaining = budget.anthropicFallbackLimit(afterOpenAIElapsed: openAIElapsed) else {
                    throw KoreanCleanupFallbackReason.overallTimeout
                }
                return try await anthropicOrThrow(
                    transcript: transcript,
                    systemPrompt: systemPrompt,
                    apiKey: anthropicKey,
                    budget: budget.withAnthropicOverall(remaining),
                    models: models
                )
            }
        case .anthropicThenOpenAI:
            guard let apiKey = credentials.anthropicToken else {
                throw KoreanCleanupFallbackReason.requestFailed
            }
            let clock = ContinuousClock()
            let started = clock.now
            let anthropic = await completeAnthropic(
                transcript: transcript,
                systemPrompt: systemPrompt,
                apiKey: apiKey,
                budget: budget,
                models: models
            )
            switch anthropic {
            case .success(let text):
                return text
            case .failure(let reason):
                try Task.checkCancellation()
                logger.error(
                    "Anthropic cleanup fell back reason=\(String(describing: reason), privacy: .public)"
                )
                guard KoreanCleanupPolicy.shouldFallBackToAnthropic(reason, hasAnthropicKey: keys.openAI),
                    let openAIKey = credentials.openAIToken
                else {
                    throw reason
                }
                let anthropicElapsed = seconds(from: started.duration(to: clock.now))
                guard let remaining = budget.openAIFallbackLimit(afterAnthropicElapsed: anthropicElapsed) else {
                    throw KoreanCleanupFallbackReason.overallTimeout
                }
                let openAI = await completeOpenAI(
                    transcript: transcript,
                    systemPrompt: systemPrompt,
                    apiKey: openAIKey,
                    budget: budget.withOpenAIOverall(remaining),
                    models: models
                )
                switch openAI {
                case .success(let text):
                    return text
                case .failure(let openAIReason):
                    try Task.checkCancellation()
                    throw openAIReason
                }
            }
        }
    }

    private static func anthropicOrThrow(
        transcript: String,
        systemPrompt: String,
        apiKey: String,
        budget: KoreanCleanupBudget,
        models: KoreanCleanupModelChoice
    ) async throws -> String {
        switch await completeAnthropic(
            transcript: transcript,
            systemPrompt: systemPrompt,
            apiKey: apiKey,
            budget: budget,
            models: models
        ) {
        case .success(let text):
            return text
        case .failure(let reason):
            try Task.checkCancellation()
            logger.error(
                "Anthropic cleanup failed reason=\(String(describing: reason), privacy: .public); pasting the transcript"
            )
            throw reason
        }
    }

    private static func completeOpenAI(
        transcript: String,
        systemPrompt: String,
        apiKey: String,
        budget: KoreanCleanupBudget,
        models: KoreanCleanupModelChoice
    ) async -> Result<String, KoreanCleanupFallbackReason> {
        let body: Data
        do {
            body = try KoreanCleanupRequestBuilder.openAIJSON(
                systemPrompt: systemPrompt,
                transcript: transcript,
                maxTokens: budget.maxTokens,
                model: models.openAI
            )
        } catch {
            return .failure(.requestFailed)
        }

        guard let url = URL(string: AIProvider.openAI.baseURL) else {
            return .failure(.requestFailed)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = body
        request.timeoutInterval = budget.anthropicOverall

        let flag = FirstTokenFlag()
        let clock = ContinuousClock()
        let started = clock.now

        return await withDeadlines(
            firstToken: budget.openAIFirstToken,
            overall: budget.openAIOverall,
            flag: flag
        ) { [request] in
            await readStream(
                session: session,
                request: request,
                clock: clock,
                started: started,
                flag: flag,
                label: "openai/\(models.openAI)",
                overallLimit: budget.openAIOverall,
                firstTokenLimit: budget.openAIFirstToken,
                enforcesFirstTokenDeadline: true,
                parse: KoreanCleanupStreamParser.openAIEvent(fromLine:)
            )
        }
    }

    private static func completeAnthropic(
        transcript: String,
        systemPrompt: String,
        apiKey: String,
        budget: KoreanCleanupBudget,
        models: KoreanCleanupModelChoice
    ) async -> Result<String, KoreanCleanupFallbackReason> {
        let body: Data
        do {
            body = try KoreanCleanupRequestBuilder.anthropicJSON(
                systemPrompt: systemPrompt,
                transcript: transcript,
                maxTokens: budget.maxTokens,
                model: models.anthropic,
                effort: models.anthropicEffort
            )
        } catch {
            return .failure(.requestFailed)
        }

        guard let url = URL(string: AIProvider.anthropic.baseURL) else {
            return .failure(.requestFailed)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(KoreanCleanupModels.anthropicVersion, forHTTPHeaderField: "anthropic-version")
        request.httpBody = body
        request.timeoutInterval = budget.anthropicOverall

        let clock = ContinuousClock()
        let started = clock.now
        let flag = FirstTokenFlag()

        return await withDeadlines(firstToken: nil, overall: budget.anthropicOverall, flag: flag) { [request] in
            await readStream(
                session: session,
                request: request,
                clock: clock,
                started: started,
                flag: flag,
                label: "anthropic/\(models.anthropic) effort=\(models.anthropicEffort.map { String(describing: $0) } ?? "none")",
                overallLimit: budget.anthropicOverall,
                firstTokenLimit: budget.anthropicOverall,
                enforcesFirstTokenDeadline: false,
                parse: KoreanCleanupStreamParser.anthropicEvent(fromLine:)
            )
        }
    }

    /// Runs one request in its own task, so a deadline cancels that request and not the shared
    /// session. Cancelling the caller cancels the request too.
    private static func withDeadlines(
        firstToken: TimeInterval?,
        overall: TimeInterval,
        flag: FirstTokenFlag,
        read: @escaping @Sendable () async -> Result<String, KoreanCleanupFallbackReason>
    ) async -> Result<String, KoreanCleanupFallbackReason> {
        let reader = Task { await read() }
        return await withTaskCancellationHandler {
            await withTaskGroup(of: Void.self) { group in
                if let firstToken {
                    group.addTask {
                        try? await Task.sleep(for: .seconds(firstToken))
                        if !flag.isMarked {
                            reader.cancel()
                        }
                    }
                }
                group.addTask {
                    try? await Task.sleep(for: .seconds(overall))
                    reader.cancel()
                }
                let result = await reader.value
                group.cancelAll()
                return result
            }
        } onCancel: {
            reader.cancel()
        }
    }

    /// Opens a connection to the provider the cleanup will call first, so the cleanup request does
    /// not wait for DNS, TCP and TLS. The request carries no transcript and no key.
    static func prewarm(
        credentials: KoreanCleanupCredentials,
        selectedProvider: String?,
        selectedModel: String?,
        promptId: UUID?
    ) {
        let baseURL: String
        switch KoreanCleanupPolicy.route(
            keys: credentials.keys,
            selectedProvider: selectedProvider,
            selectedModel: selectedModel,
            promptId: promptId
        ) {
        case .pasteTranscript:
            return
        case .anthropicOnly, .anthropicThenOpenAI:
            baseURL = AIProvider.anthropic.baseURL
        case .openAIThenAnthropic:
            baseURL = AIProvider.openAI.baseURL
        }
        guard let url = URL(string: baseURL) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        session.dataTask(with: request).resume()
    }

    private static func readStream(
        session: URLSession,
        request: URLRequest,
        clock: ContinuousClock,
        started: ContinuousClock.Instant,
        flag: FirstTokenFlag,
        label: String,
        overallLimit: TimeInterval,
        firstTokenLimit: TimeInterval,
        enforcesFirstTokenDeadline: Bool,
        parse: (String) -> KoreanCleanupStreamEvent
    ) async -> Result<String, KoreanCleanupFallbackReason> {
        var headersElapsed: TimeInterval?
        var firstTokenElapsed: TimeInterval?
        var outputChars = 0
        let result = await readStreamBody(
            session: session,
            request: request,
            clock: clock,
            started: started,
            flag: flag,
            metricsDelegate: CleanupNetworkMetricsLogger(label: label),
            overallLimit: overallLimit,
            firstTokenLimit: firstTokenLimit,
            enforcesFirstTokenDeadline: enforcesFirstTokenDeadline,
            parse: parse,
            headersElapsed: &headersElapsed,
            firstTokenElapsed: &firstTokenElapsed,
            outputChars: &outputChars
        )
        let outcome: String
        switch result {
        case .success: outcome = "success"
        case .failure(let reason): outcome = String(describing: reason)
        }
        logger.notice(
            "Cleanup call label=\(label, privacy: .public) outcome=\(outcome, privacy: .public) headersMs=\(milliseconds(headersElapsed), privacy: .public) firstTokenMs=\(milliseconds(firstTokenElapsed), privacy: .public) completionMs=\(milliseconds(seconds(from: started.duration(to: clock.now))), privacy: .public) outputChars=\(outputChars, privacy: .public)"
        )
        return result
    }

    private static func milliseconds(_ interval: TimeInterval?) -> Int {
        interval.map { Int(($0 * 1000).rounded()) } ?? -1
    }

    private static func readStreamBody(
        session: URLSession,
        request: URLRequest,
        clock: ContinuousClock,
        started: ContinuousClock.Instant,
        flag: FirstTokenFlag,
        metricsDelegate: URLSessionTaskDelegate,
        overallLimit: TimeInterval,
        firstTokenLimit: TimeInterval,
        enforcesFirstTokenDeadline: Bool,
        parse: (String) -> KoreanCleanupStreamEvent,
        headersElapsed: inout TimeInterval?,
        firstTokenElapsed: inout TimeInterval?,
        outputChars: inout Int
    ) async -> Result<String, KoreanCleanupFallbackReason> {
        do {
            let (bytes, response) = try await session.bytes(for: request, delegate: metricsDelegate)
            headersElapsed = seconds(from: started.duration(to: clock.now))
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                var body = ""
                for try await line in bytes.lines {
                    body += line
                    if body.count > 2000 { break }
                }
                let error = (try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])?["error"]
                    as? [String: Any]
                let errorType = error?["type"] as? String ?? error?["code"] as? String ?? "unknown"
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                // Auth errors can echo part of the key, so their message is dropped; other messages
                // can echo the request, so they stay private.
                let errorMessage =
                    [401, 403].contains(status) ? "" : String((error?["message"] as? String ?? "").prefix(200))
                logger.error(
                    "Cleanup HTTP failure status=\(status, privacy: .public) type=\(errorType, privacy: .public) message=\(errorMessage, privacy: .private)"
                )
                return .failure(.requestFailed)
            }

            var text = ""
            var sawToken = false
            defer { outputChars = text.count }
            for try await line in bytes.lines {
                let elapsed = seconds(from: started.duration(to: clock.now))
                if elapsed > overallLimit {
                    return .failure(.overallTimeout)
                }
                switch parse(line) {
                case .ignore:
                    continue
                case .done:
                    return finish(
                        text: text,
                        sawToken: sawToken,
                        firstTokenElapsed: firstTokenElapsed,
                        completionElapsed: elapsed,
                        overallLimit: overallLimit,
                        firstTokenLimit: firstTokenLimit,
                        enforcesFirstTokenDeadline: enforcesFirstTokenDeadline
                    )
                case .content(let piece):
                    if !piece.isEmpty, !sawToken {
                        sawToken = true
                        firstTokenElapsed = elapsed
                        flag.mark()
                        if enforcesFirstTokenDeadline, elapsed > firstTokenLimit {
                            return .failure(.firstTokenTimeout)
                        }
                    }
                    text += piece
                case .truncated:
                    return .failure(.outputTruncated)
                case .malformed:
                    return .failure(.requestFailed)
                }
            }

            let elapsed = seconds(from: started.duration(to: clock.now))
            return finish(
                text: text,
                sawToken: sawToken,
                firstTokenElapsed: firstTokenElapsed,
                completionElapsed: elapsed,
                overallLimit: overallLimit,
                firstTokenLimit: firstTokenLimit,
                enforcesFirstTokenDeadline: enforcesFirstTokenDeadline
            )
        } catch {
            let elapsed = seconds(from: started.duration(to: clock.now))
            let reason = KoreanCleanupOpenAITiming.stalledReason(
                sawToken: flag.isMarked,
                elapsed: elapsed,
                firstTokenLimit: enforcesFirstTokenDeadline ? firstTokenLimit : overallLimit,
                overallLimit: overallLimit
            )
            return .failure(reason)
        }
    }

    private static func finish(
        text: String,
        sawToken: Bool,
        firstTokenElapsed: TimeInterval?,
        completionElapsed: TimeInterval,
        overallLimit: TimeInterval,
        firstTokenLimit: TimeInterval,
        enforcesFirstTokenDeadline: Bool
    ) -> Result<String, KoreanCleanupFallbackReason> {
        let decision = KoreanCleanupOpenAITiming.decision(
            failed: false,
            sawToken: sawToken,
            firstTokenElapsed: firstTokenElapsed,
            completionElapsed: completionElapsed,
            firstTokenLimit: enforcesFirstTokenDeadline ? firstTokenLimit : overallLimit,
            overallLimit: overallLimit
        )
        switch decision {
        case .accept:
            let filtered = AIEnhancementOutputFilter.filter(text)
            guard !filtered.isEmpty else {
                return .failure(.requestFailed)
            }
            return .success(filtered)
        case .fallBack(let reason):
            return .failure(reason)
        case .keepWaiting:
            return .failure(.requestFailed)
        }
    }

    /// Shared by every cleanup call, so a connection opened by `prewarm` or an earlier call is reused.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    private static func seconds(from duration: Duration) -> TimeInterval {
        let components = duration.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}

private final class FirstTokenFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    func mark() {
        lock.lock()
        marked = true
        lock.unlock()
    }

    var isMarked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return marked
    }
}

/// Logs where the connection time of one cleanup call went, so a fresh DNS/TCP/TLS setup
/// can be told apart from model latency.
private final class CleanupNetworkMetricsLogger: NSObject, URLSessionTaskDelegate {
    private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "KoreanCleanup")
    private let label: String

    init(label: String) {
        self.label = label
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let transaction = metrics.transactionMetrics.last else { return }
        func ms(_ start: Date?, _ end: Date?) -> Int {
            guard let start, let end else { return -1 }
            return Int((end.timeIntervalSince(start) * 1000).rounded())
        }
        Self.logger.notice(
            "Cleanup network label=\(self.label, privacy: .public) reused=\(transaction.isReusedConnection, privacy: .public) dnsMs=\(ms(transaction.domainLookupStartDate, transaction.domainLookupEndDate), privacy: .public) connectMs=\(ms(transaction.connectStartDate, transaction.connectEndDate), privacy: .public) tlsMs=\(ms(transaction.secureConnectionStartDate, transaction.secureConnectionEndDate), privacy: .public) requestToResponseMs=\(ms(transaction.requestStartDate, transaction.responseStartDate), privacy: .public) protocol=\(transaction.networkProtocolName ?? "unknown", privacy: .public)"
        )
    }
}
