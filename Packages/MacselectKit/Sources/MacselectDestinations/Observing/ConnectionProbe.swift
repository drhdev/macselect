import Foundation
import Network

/// Checks whether a host accepts a TCP connection, with a time limit. One short connection per check, no
/// retries in the background; it is closed again right away.
struct ConnectionProbe: HostProbing {
    var timeout: Duration

    init(timeout: Duration = .seconds(5)) {
        self.timeout = timeout
    }

    func isReachable(host: String, port: Int) async -> Bool {
        guard !host.isEmpty, let port = UInt16(exactly: port), let endpointPort = NWEndpoint.Port(rawValue: port)
        else { return false }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: endpointPort)
        let timeout = timeout
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                let connection = NetworkConnection(to: endpoint) { TCP() }
                do {
                    // An empty send completes once the connection is established and transfers nothing.
                    try await connection.send(Data())
                    return true
                } catch {
                    return false
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout, tolerance: .seconds(1))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }
}
