import ComposableArchitecture
import Foundation

@testable import Features

/// The machine's end of a connection. Records what it is sent and replies only when told to.
final class FakeMachine: Sendable {
    let transport: MachineTransport
    private let sentText = LockIsolated<[String]>([])
    private let disconnected = LockIsolated(false)
    private let packets: AsyncStream<Data>.Continuation

    var sent: [String] { sentText.value }
    var isDisconnected: Bool { disconnected.value }

    init() {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        packets = continuation
        transport = MachineTransport(
            send: { [sentText] data in
                sentText.withValue { $0.append(String(decoding: data, as: UTF8.self)) }
            },
            received: stream,
            disconnect: { [disconnected] in
                disconnected.setValue(true)
                continuation.finish()
            }
        )
    }

    func reply(_ text: String) {
        packets.yield(Data(text.utf8))
    }

    func dropConnection() {
        packets.finish()
    }
}

/// Waits until the condition holds, and gives up after about a second so that a test can fail.
func eventually(
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () -> Bool
) async {
    for _ in 0..<1000 where !condition() {
        try? await Task.sleep(for: .milliseconds(1))
    }
}

/// Gives other tasks time to run, before checking that something did not happen.
func settle() async {
    try? await Task.sleep(for: .milliseconds(50))
}

extension TestClock<Duration> {
    /// Whether something is still sleeping on this clock.
    var isBeingWaitedOn: Bool {
        get async {
            do {
                try await checkSuspension()
                return false
            } catch {
                return true
            }
        }
    }
}
