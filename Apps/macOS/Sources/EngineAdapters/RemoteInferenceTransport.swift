import Foundation
import TimeTugKit

/// The HTTPS exchange; tests substitute a script.
typealias RemoteHTTP = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

/// Why the last request did not get an answer, for the connection test's message. Never carries a key or a body.
enum RemoteSendIssue: Equatable {
    case noKey, badKey, rateLimited, dailyLimit, offline, timedOut, serverError
}

/// A local ceiling on requests, so a busy calendar cannot run up a bill. The daily count survives a restart.
final class RemoteUsageLimiter: @unchecked Sendable {
    private static let dayKey = "remoteInference.usage.day.v1"
    private static let countKey = "remoteInference.usage.count.v1"

    private let lock = NSLock()
    private let defaults: UserDefaults
    private let perMinute: Int
    private let perDay: Int
    private let now: @Sendable () -> Date
    private var recent: [Date] = []

    init(defaults: UserDefaults, perMinute: Int = 20, perDay: Int = 200, now: @escaping @Sendable () -> Date = Date.init) {
        self.defaults = defaults
        self.perMinute = perMinute
        self.perDay = perDay
        self.now = now
    }

    /// Counts one request, or says why it may not be sent.
    func refusal() -> RemoteSendIssue? {
        lock.withLock {
            let time = now()
            recent.removeAll { time.timeIntervalSince($0) >= 60 }
            let day = Int(time.timeIntervalSince1970 / 86_400)
            let used = defaults.integer(forKey: Self.dayKey) == day ? defaults.integer(forKey: Self.countKey) : 0
            if used >= perDay { return .dailyLimit }
            if recent.count >= perMinute { return .rateLimited }
            recent.append(time)
            defaults.set(day, forKey: Self.dayKey)
            defaults.set(used + 1, forKey: Self.countKey)
            return nil
        }
    }
}

/// Sends one provider's requests: only to that provider's address, with the key attached here and nowhere else. It logs
/// nothing.
final class RemoteInferenceTransport: RemoteTransport, @unchecked Sendable {
    /// Inside the engine's 30 second deadline.
    private static let timeout: TimeInterval = 25
    private static let largestReply = 1_000_000

    private let kind: RemoteProviderKind
    private let keys: RemoteKeyStore
    private let limiter: RemoteUsageLimiter
    private let http: RemoteHTTP
    private let lock = NSLock()
    private var issue: RemoteSendIssue?

    var lastIssue: RemoteSendIssue? { lock.withLock { issue } }

    init(kind: RemoteProviderKind, keys: RemoteKeyStore, limiter: RemoteUsageLimiter,
         http: @escaping RemoteHTTP = RemoteInferenceTransport.urlSession) {
        self.kind = kind
        self.keys = keys
        self.limiter = limiter
        self.http = http
    }

    func send(request: RemoteRequest) async -> RemoteReply {
        guard request.url == kind.endpoint, let url = URL(string: kind.endpoint) else { return finish(.serverError, .failed) }
        guard let key = await keys.key(for: kind) else { return finish(.noKey, .failed) }
        if let refusal = limiter.refusal() { return finish(refusal, .failed) }

        var outgoing = URLRequest(url: url, timeoutInterval: Self.timeout)
        outgoing.httpMethod = "POST"
        for (name, value) in request.headers { outgoing.setValue(value, forHTTPHeaderField: name) }
        let authorization = kind.authorizationHeader(key: key)
        outgoing.setValue(authorization.value, forHTTPHeaderField: authorization.name)
        outgoing.httpBody = request.body
        do {
            let (data, response) = try await http(outgoing)
            guard data.count <= Self.largestReply else { return finish(.serverError, .failed) }
            let status = response.statusCode
            let issue: RemoteSendIssue? = switch status {
            case 200..<300: nil
            case 401, 403: .badKey
            case 429: .rateLimited
            default: .serverError
            }
            return finish(issue, .response(status: UInt16(clamping: status), body: data))
        } catch let error as URLError {
            switch error.code {
            case .timedOut: return finish(.timedOut, .failed)
            case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .networkConnectionLost:
                return finish(.offline, .unavailable)
            default: return finish(.serverError, .failed)
            }
        } catch {
            return finish(.serverError, .failed)
        }
    }

    private func finish(_ issue: RemoteSendIssue?, _ reply: RemoteReply) -> RemoteReply {
        lock.withLock { self.issue = issue }
        return reply
    }

    /// A redirect could carry the key to another host, so none is followed.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)

    static let urlSession: RemoteHTTP = { request in
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}
