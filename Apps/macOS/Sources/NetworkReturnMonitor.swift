import Foundation
import Network

/// Reports once each time the network becomes reachable again, so a poll that backed off can refresh at once.
@MainActor
final class NetworkReturnMonitor {
    private let monitor = NWPathMonitor()

    /// `onReturn` runs on the main actor each time the network returns after being unreachable.
    init(onReturn: @escaping @MainActor () -> Void) {
        let wasSatisfied = PathState()
        monitor.pathUpdateHandler = { path in
            let satisfied = path.status == .satisfied
            guard wasSatisfied.update(to: satisfied), satisfied else { return }
            Task { @MainActor in onReturn() }
        }
        monitor.start(queue: DispatchQueue(label: "com.timetug.network-path"))
    }
}

/// Last reported network reachability; the path handler runs on one serial queue, the lock keeps it Sendable.
private final class PathState: @unchecked Sendable {
    private let lock = NSLock()
    private var satisfied = true

    /// Stores `new` and returns whether it differs from the previous value.
    func update(to new: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        defer { satisfied = new }
        return satisfied != new
    }
}
