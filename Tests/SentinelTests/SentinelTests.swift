import Testing
import Foundation
@testable import Sentinel

// MARK: - Test Engines

/// Returns a 200 response and counts how often it was called, without hitting live servers.
final class MockNetworkEngine: NetworkEngine {
    let calls = CallCounter()
    let responseHeaders: [String: String]

    init(responseHeaders: [String: String] = [:]) {
        self.responseHeaders = responseHeaders
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        await calls.increment()
        let mockData = Data(#"{"status": "success"}"#.utf8)
        let mockResponse = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: responseHeaders)!
        return (mockData, mockResponse)
    }
}

/// Always fails like an unreachable host.
final class FailingNetworkEngine: NetworkEngine {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        throw URLError(.cannotFindHost)
    }
}

actor CallCounter {
    private(set) var value = 0
    func increment() { value += 1 }
}

private let testURL = URL(string: "https://api.example.com/v1/orders")!
private let enabled = SentinelConfiguration(isEnabled: true)

/// Polls `condition` until it holds, yielding between checks (for work finished by detached tasks).
private func eventually(
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () async -> Bool
) async -> Bool {
    for _ in 0..<200 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

// MARK: - Interceptor

@Suite("Interceptor")
struct InterceptorTests {

    @Test("Successful requests are logged with their response")
    func logsSuccessfulRequests() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        let interceptor = SentinelInterceptor(innerEngine: MockNetworkEngine(), inspector: inspector)

        _ = try await interceptor.data(for: URLRequest(url: testURL))

        var iterator = await inspector.transactionStream.makeAsyncIterator()
        let logs = try #require(await iterator.next())
        #expect(logs.count == 1)
        #expect(logs.first?.request.url == testURL)
        #expect(logs.first?.statusCode == 200)
        #expect(logs.first?.isComplete == true)
        #expect(logs.first?.isSimulated == false)
    }

    @Test("A failing inner engine is recorded as an error, not left in flight")
    func recordsInnerEngineErrors() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        let interceptor = SentinelInterceptor(innerEngine: FailingNetworkEngine(), inspector: inspector)

        await #expect(throws: URLError(.cannotFindHost)) {
            try await interceptor.data(for: URLRequest(url: testURL))
        }

        let transaction = try #require(await inspector.transactions.first)
        #expect((transaction.error as? URLError)?.code == .cannotFindHost)
        #expect(transaction.isComplete)
    }

    @Test("When disabled, requests pass straight through and nothing is logged")
    func disabledPassesThrough() async throws {
        let inspector = SentinelInspector(configuration: SentinelConfiguration(isEnabled: false))
        await inspector.setChaosMode(true)
        let engine = MockNetworkEngine()
        let interceptor = SentinelInterceptor(innerEngine: engine, inspector: inspector)

        let (_, response) = try await interceptor.data(for: URLRequest(url: testURL))

        #expect((response as? HTTPURLResponse)?.statusCode == 200, "Chaos must never fire while disabled.")
        #expect(await engine.calls.value == 1)
        #expect(await inspector.transactions.isEmpty)
    }
}

// MARK: - Chaos Mode

@Suite("Chaos Mode")
struct ChaosModeTests {

    @Test("An HTTP chaos outcome returns a synthetic response and never calls the network")
    func httpOutcome() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        await inspector.setChaosMode(true)
        await inspector.setChaosConfiguration(.paymentRequired)
        let engine = MockNetworkEngine()
        let interceptor = SentinelInterceptor(innerEngine: engine, inspector: inspector)

        let (_, response) = try await interceptor.data(for: URLRequest(url: testURL))

        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode == 402)
        #expect(http.value(forHTTPHeaderField: ChaosConfiguration.simulatedHeaderField) == "true")
        #expect(await engine.calls.value == 0)

        let transaction = try #require(await inspector.transactions.first)
        #expect(transaction.isSimulated)
        #expect(transaction.statusCode == 402)
    }

    @Test("A transport chaos outcome throws a URLError and records it")
    func transportOutcome() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        await inspector.setChaosMode(true)
        await inspector.setChaosConfiguration(.offline)
        let engine = MockNetworkEngine()
        let interceptor = SentinelInterceptor(innerEngine: engine, inspector: inspector)

        let error = await #expect(throws: URLError.self) {
            try await interceptor.data(for: URLRequest(url: testURL))
        }
        #expect(error?.code == .notConnectedToInternet)
        #expect(await engine.calls.value == 0)

        let transaction = try #require(await inspector.transactions.first)
        #expect(transaction.isSimulated)
        #expect(transaction.isComplete, "A chaos failure must not leave the row spinning.")
    }

    @Test("Default chaos outcome is 503 Service Unavailable")
    func defaultOutcome() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        await inspector.setChaosMode(true)
        let interceptor = SentinelInterceptor(innerEngine: MockNetworkEngine(), inspector: inspector)

        let (_, response) = try await interceptor.data(for: URLRequest(url: testURL))
        #expect((response as? HTTPURLResponse)?.statusCode == 503)
    }

    @Test("Sentinel.enableChaosMode is applied before it returns")
    func enableChaosModeIsImmediate() async {
        await Sentinel.enableChaosMode(true)
        #expect(await Sentinel.inspector.getChaosMode())
        await Sentinel.enableChaosMode(false)
        #expect(await Sentinel.inspector.getChaosMode() == false)
    }
}

// MARK: - Inspector

@Suite("Inspector")
struct InspectorTests {

    @Test("Every subscriber receives updates, not just the most recent one")
    func multipleSubscribers() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        var first = await inspector.transactionStream.makeAsyncIterator()
        var second = await inspector.transactionStream.makeAsyncIterator()

        _ = await inspector.logRequest(URLRequest(url: testURL))

        #expect(await first.next()?.count == 1)
        #expect(await second.next()?.count == 1)
    }

    @Test("Ended streams unregister themselves")
    func streamsUnregister() async {
        let inspector = SentinelInspector(configuration: enabled)
        let task = Task {
            for await _ in await inspector.transactionStream {}
        }
        #expect(await eventually { await inspector.subscriberCount == 1 })

        task.cancel()
        #expect(await eventually { await inspector.subscriberCount == 0 })
    }

    @Test("Only the newest maxTransactions are kept")
    func capsHistory() async {
        let inspector = SentinelInspector(configuration: SentinelConfiguration(isEnabled: true, maxTransactions: 3))
        var ids: [UUID] = []
        for index in 0..<5 {
            ids.append(await inspector.logRequest(URLRequest(url: testURL.appending(path: "\(index)"))))
        }

        let kept = await inspector.transactions.map(\.id)
        #expect(kept == Array(ids.suffix(3).reversed()))
    }

    @Test("Lowering maxTransactions trims existing history")
    func trimsOnReconfigure() async {
        let inspector = SentinelInspector(configuration: enabled)
        for _ in 0..<5 { _ = await inspector.logRequest(URLRequest(url: testURL)) }

        await inspector.updateConfiguration(SentinelConfiguration(isEnabled: true, maxTransactions: 2))
        #expect(await inspector.transactions.count == 2)
    }

    @Test("clearTransactions empties the log")
    func clears() async {
        let inspector = SentinelInspector(configuration: enabled)
        _ = await inspector.logRequest(URLRequest(url: testURL))
        await inspector.clearTransactions()
        #expect(await inspector.transactions.isEmpty)
    }

    @Test("Response bodies are dropped when capture is off")
    func skipsBodies() async throws {
        let inspector = SentinelInspector(configuration: SentinelConfiguration(isEnabled: true, capturesResponseBodies: false))
        let interceptor = SentinelInterceptor(innerEngine: MockNetworkEngine(), inspector: inspector)

        let (data, _) = try await interceptor.data(for: URLRequest(url: testURL))

        #expect(!data.isEmpty, "The caller still gets the body.")
        #expect(await inspector.transactions.first?.data == nil)
    }
}

// MARK: - Redaction

@Suite("Redaction")
struct RedactionTests {

    @Test("Sensitive request and response headers are redacted in the log only")
    func redactsHeaders() async throws {
        let inspector = SentinelInspector(configuration: enabled)
        let engine = MockNetworkEngine(responseHeaders: ["Set-Cookie": "session=abc", "Content-Type": "application/json"])
        let interceptor = SentinelInterceptor(innerEngine: engine, inspector: inspector)

        var request = URLRequest(url: testURL)
        request.setValue("Bearer secret", forHTTPHeaderField: "authorization")
        request.setValue("1.0", forHTTPHeaderField: "X-App-Version")

        let (_, response) = try await interceptor.data(for: request)

        // What the app receives is untouched.
        #expect((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Set-Cookie") == "session=abc")

        // What Sentinel stores is redacted.
        let logged = try #require(await inspector.transactions.first)
        #expect(logged.request.value(forHTTPHeaderField: "Authorization") == SentinelConfiguration.redactionMarker)
        #expect(logged.request.value(forHTTPHeaderField: "X-App-Version") == "1.0")
        let loggedResponse = try #require(logged.response as? HTTPURLResponse)
        #expect(loggedResponse.value(forHTTPHeaderField: "Set-Cookie") == SentinelConfiguration.redactionMarker)
        #expect(loggedResponse.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(loggedResponse.statusCode == 200)
    }
}

// MARK: - View Model

@Suite("View Model")
@MainActor
struct ViewModelTests {

    @Test("The view model is released when the view goes away, and stops listening")
    func releasesAndUnsubscribes() async {
        let inspector = SentinelInspector(configuration: enabled)
        weak var weakViewModel: SentinelViewModel?
        do {
            let viewModel = SentinelViewModel(inspector: inspector)
            weakViewModel = viewModel
            #expect(await eventually { await inspector.subscriberCount == 1 })
        }

        #expect(weakViewModel == nil)
        #expect(await eventually { await inspector.subscriberCount == 0 })
    }

    @Test("Rapid chaos toggles settle on the last value")
    func rapidToggles() async {
        let inspector = SentinelInspector(configuration: enabled)
        let viewModel = SentinelViewModel(inspector: inspector)

        for _ in 0..<5 { viewModel.toggleChaosMode() }

        #expect(viewModel.isChaosModeEnabled)
        #expect(await eventually { await inspector.getChaosMode() == true })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await inspector.getChaosMode() == true)
    }

    @Test("The view model receives logged transactions")
    func receivesTransactions() async {
        let inspector = SentinelInspector(configuration: enabled)
        let viewModel = SentinelViewModel(inspector: inspector)
        #expect(await eventually { await inspector.subscriberCount == 1 })

        _ = await inspector.logRequest(URLRequest(url: testURL))
        #expect(await eventually { viewModel.transactions.count == 1 })
    }
}
