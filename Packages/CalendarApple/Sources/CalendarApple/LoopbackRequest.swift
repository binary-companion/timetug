import Foundation

extension Array where Element == URLQueryItem {
    /// The item named `name` only when it occurs once; nil when it is absent or repeated.
    func unique(named name: String) -> URLQueryItem? {
        let matches = filter { $0.name == name }
        return matches.count == 1 ? matches[0] : nil
    }
}

enum LoopbackRequest {
    /// The full URL of an OAuth redirect: a `GET` whose target's query has `code` or `error`. Anything else
    /// (favicon, probes) is nil so the listener keeps waiting.
    static func redirectURL(from data: Data, port: UInt16, expectedPath: String, expectedState: String) -> URL? {
        guard let text = String(data: data, encoding: .utf8),
              let line = text.components(separatedBy: "\r\n").first else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count == 3, parts[0] == "GET", parts[2] == "HTTP/1.1",
              parts[1].hasPrefix("/"), !parts[1].hasPrefix("//"),
              let components = URLComponents(string: "http://127.0.0.1:\(port)\(parts[1])"),
              components.path == expectedPath,
              components.host == "127.0.0.1", components.port == Int(port),
              let items = components.queryItems,
              items.unique(named: "state")?.value == expectedState,
              items.filter({ $0.name == "code" || $0.name == "error" }).count == 1 else { return nil }
        return components.url
    }
}
