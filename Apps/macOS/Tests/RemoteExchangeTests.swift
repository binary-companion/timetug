import Network
import TimeTugKit
import XCTest
@testable import TimeTug

/// The real `URLSession` exchange against a server on this Mac. Redirects, decompression and time limits belong to
/// `URLSession`, so a fake cannot show them.
final class RemoteExchangeTests: XCTestCase {
    private var servers: [LoopbackServer] = []

    override func tearDown() {
        servers.forEach { $0.stop() }
        servers = []
        super.tearDown()
    }

    private func server(_ script: @escaping @Sendable (NWConnection) -> Void) throws -> LoopbackServer {
        let server = try LoopbackServer(script)
        servers.append(server)
        return server
    }

    /// 100,000 letters "a" in 133 bytes of gzip.
    private static let compressed = Data(base64Encoded:
        "H4sIAAAAAAAC/+3BMQEAAADCoKzrX8IaHkABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
            + "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAArwaH+uIboIYBAA==")!

    private static func compressedReply(_ connection: NWConnection) {
        connection.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Encoding: gzip\r\n"
            + "Content-Length: \(compressed.count)\r\nConnection: close\r\n\r\n")
        connection.write(compressed)
    }

    func testARedirectIsNotFollowed() async throws {
        let server = try server { connection in
            connection.write("HTTP/1.1 307 Temporary Redirect\r\nLocation: /elsewhere\r\n"
                + "Content-Length: 0\r\nConnection: close\r\n\r\n")
        }
        let result = await run(RemoteInferenceTransport.exchange(), server)
        XCTAssertEqual(try result?.get().status, 307)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(server.paths, ["/start"], "nothing was sent to the new address")
    }

    /// The server never finishes, so only a limit applied while reading can end this.
    func testAReplyOverTheLimitStopsBeingRead() async throws {
        let server = try server { connection in
            connection.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 10000000\r\n\r\n")
            connection.write(Data(repeating: 0x61, count: 2_000))
        }
        let result = await run(RemoteInferenceTransport.exchange(largestReply: 1_000), server)
        XCTAssertEqual(result?.failureCode, .dataLengthExceedsMaximum)
    }

    func testTheLimitCountsTheDecompressedReply() async throws {
        let server = try server(Self.compressedReply)
        let result = await run(RemoteInferenceTransport.exchange(largestReply: 50_000), server)
        XCTAssertEqual(result?.failureCode, .dataLengthExceedsMaximum)
    }

    func testAReplyAtTheLimitIsReturnedWhole() async throws {
        let server = try server(Self.compressedReply)
        let result = await run(RemoteInferenceTransport.exchange(largestReply: 100_000), server)
        XCTAssertEqual(try result?.get().body, Data(repeating: 0x61, count: 100_000))
    }

    /// A byte every 100 ms never leaves the request idle, so only a total limit can end it.
    func testTheTimeLimitIsTotalNotIdle() async throws {
        let server = try server { connection in
            connection.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 1000000\r\n\r\n")
            connection.trickle()
        }
        let result = await run(RemoteInferenceTransport.exchange(timeout: 1), server)
        XCTAssertEqual(result?.failureCode, .timedOut)
    }

    func testCancellingClosesTheConnection() async throws {
        let server = try server { connection in
            connection.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 1000000\r\n\r\n")
            connection.trickle()
        }
        let http = RemoteInferenceTransport.exchange()
        let url = server.url
        let task = Task { _ = try await http(URLRequest(url: url)) }
        let asked = await eventually { !server.paths.isEmpty }
        XCTAssertTrue(asked)
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        let closed = await eventually { server.closedByClient }
        XCTAssertTrue(closed)
    }

    /// Runs one exchange. Returns nil, rather than hanging the run, when it does not end in five seconds.
    private func run(_ http: @escaping RemoteHTTP, _ server: LoopbackServer) async -> Result<Reply, Error>? {
        let ended = expectation(description: "the exchange ended")
        let box = Box()
        let url = server.url
        let task = Task {
            do {
                let (body, response) = try await http(URLRequest(url: url))
                box.value = .success(Reply(status: response.statusCode, body: body))
            } catch {
                box.value = .failure(error)
            }
            ended.fulfill()
        }
        await fulfillment(of: [ended], timeout: 5)
        let value = box.value
        task.cancel()
        return value
    }

    struct Reply {
        let status: Int
        let body: Data
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Result<Reply, Error>?
        var value: Result<Reply, Error>? {
            get { lock.withLock { stored } } set { lock.withLock { stored = newValue } }
        }
    }
}

private extension Result where Success == RemoteExchangeTests.Reply, Failure == Error {
    var failureCode: URLError.Code? {
        if case .failure(let error) = self { (error as? URLError)?.code } else { nil }
    }
}

private extension NWConnection {
    func write(_ data: Data) { send(content: data, completion: .contentProcessed { _ in }) }
    func write(_ text: String) { write(Data(text.utf8)) }

    /// One byte every 100 ms until the connection goes away.
    func trickle() {
        send(content: Data("a".utf8), completion: .contentProcessed { [weak self] error in
            guard error == nil else { return }
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { self?.trickle() }
        })
    }
}

/// Listens on the loopback interface and answers each request with the test's script.
private final class LoopbackServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "loopback-server")
    private let lock = NSLock()
    private var connections: [NWConnection] = []
    private var _paths: [String] = []
    private var _closed = false
    private(set) var url = URL(string: "http://127.0.0.1")!

    var paths: [String] { lock.withLock { _paths } }
    var closedByClient: Bool { lock.withLock { _closed } }

    init(_ script: @escaping @Sendable (NWConnection) -> Void) throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.serve(connection, script) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            throw URLError(.cannotConnectToHost)
        }
        url = URL(string: "http://127.0.0.1:\(port.rawValue)/start")!
    }

    func stop() {
        listener.cancel()
        lock.withLock { connections }.forEach { $0.cancel() }
    }

    private func serve(_ connection: NWConnection, _ script: @escaping @Sendable (NWConnection) -> Void) {
        lock.withLock { connections.append(connection) }
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self, let data else { return }
            let words = String(decoding: data, as: UTF8.self).split(separator: " ")
            self.lock.withLock { self._paths.append(words.count > 1 ? String(words[1]) : "") }
            watchForClose(connection)
            script(connection)
        }
    }

    private func watchForClose(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] _, _, isComplete, error in
            guard let self else { return }
            if isComplete || error != nil {
                self.lock.withLock { self._closed = true }
            } else {
                watchForClose(connection)
            }
        }
    }
}
