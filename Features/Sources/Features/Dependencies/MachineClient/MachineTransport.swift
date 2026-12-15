import Foundation

/// Carries raw bytes to and from one connected machine.
struct MachineTransport: Sendable {
    var send: @Sendable (Data) -> Void
    /// Packets from the machine. Finishes when the connection drops.
    var received: AsyncStream<Data>
    var disconnect: @Sendable () -> Void
}
