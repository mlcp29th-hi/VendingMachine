import CoreLocation

extension BeaconClient {
    static func live(_ beacon: MachineBeacon) -> Self {
        let monitor = BeaconMonitor(beacon: beacon)
        return Self(
            events: {
                AsyncStream { continuation in
                    let task = Task {
                        await monitor.watch { continuation.yield($0) }
                        continuation.finish()
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            },
            authorization: { await monitor.authorization() },
            stop: { await monitor.stop() }
        )
    }
}

/// Wraps Core Location's monitor. iOS allows only one open monitor with the same name, so this
/// opens it once and keeps it.
private actor BeaconMonitor {
    private static let name = "MachineBeacon"

    private let beacon: MachineBeacon
    private var opening: Task<CLMonitor, Never>?
    /// iOS reports beacons to a closed app only while it holds a session for "Always" access.
    private var session: CLServiceSession?

    init(beacon: MachineBeacon) {
        self.beacon = beacon
    }

    func watch(_ report: @Sendable (BeaconEvent) -> Void) async {
        if session == nil { session = CLServiceSession(authorization: .always) }
        let monitor = await open()
        // Adding it again would forget whether the user is already at the machine.
        if await !isWatched(by: monitor) {
            let condition = CLMonitor.BeaconIdentityCondition(
                uuid: beacon.uuid, major: beacon.major, minor: beacon.minor
            )
            await monitor.add(condition, identifier: Self.name, assuming: .unsatisfied)
        }
        do {
            for try await event in await monitor.events where event.identifier == Self.name {
                switch event.state {
                case .satisfied: report(.arrived)
                case .unsatisfied: report(.left)
                default: break
                }
            }
        } catch {
            // The stream ends, so nothing more is reported until the app watches again.
        }
    }

    func stop() async {
        let monitor = await open()
        // The user turned the alerts on again before this ran.
        guard !Task.isCancelled else { return }
        // Before the next wait, during which `watch` may run and start a new session.
        session?.invalidate()
        session = nil
        await monitor.remove(Self.name)
    }

    func authorization() -> LocationAccess {
        switch CLLocationManager().authorizationStatus {
        case .notDetermined: .notDetermined
        case .authorizedAlways: .always
        case .authorizedWhenInUse: .whenInUse
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    private func open() async -> CLMonitor {
        if let opening { return await opening.value }
        let task = Task { await CLMonitor(Self.name) }
        opening = task
        return await task.value
    }

    /// iOS remembers conditions between launches. One with other IDs must be replaced.
    private func isWatched(by monitor: CLMonitor) async -> Bool {
        guard
            let condition = await monitor.record(for: Self.name)?.condition
                as? CLMonitor.BeaconIdentityCondition
        else { return false }
        return condition.uuid == beacon.uuid
            && condition.major == beacon.major
            && condition.minor == beacon.minor
    }
}
