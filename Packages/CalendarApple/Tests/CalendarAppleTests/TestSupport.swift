import Foundation
import Network

/// One raw TCP client to a loopback listener, for tests that need to control the exact HTTP bytes.
final class RawLoopbackClient {
    private let connection: NWConnection

    init(redirectURI: URL, label: String) {
        let port = NWEndpoint.Port(rawValue: UInt16(redirectURI.port!))!
        connection = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        connection.start(queue: DispatchQueue(label: label))
    }

    deinit { connection.cancel() }

    func cancel() { connection.cancel() }

    func send(_ text: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in continuation.resume() })
        }
    }

    /// Reads until the server closes the connection.
    func readToEnd() async -> String {
        var response = Data()
        while true {
            let (data, done): (Data?, Bool) = await withCheckedContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
                    continuation.resume(returning: (data, isComplete || error != nil))
                }
            }
            if let data { response.append(data) }
            if done { break }
        }
        return String(decoding: response, as: UTF8.self)
    }

    /// Sends one complete GET request and reads the response until the server closes the connection.
    func get(_ path: String) async -> String {
        await send("GET \(path) HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
        return await readToEnd()
    }
}

/// Raw HTTP GET that does not follow redirects; returns the response head and body text.
func rawGET(_ redirectURI: URL, path: String) async -> String {
    await RawLoopbackClient(redirectURI: redirectURI, label: "test.rawget").get(path)
}
