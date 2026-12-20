// BeaconClient 的實作：用 Core Location 的 CLMonitor 偵測販賣機的 iBeacon，
// app 關閉時 iOS 也會在偵測到時於背景喚醒 app。

import CoreLocation

extension BeaconClient {
    /// 偵測指定 iBeacon 的實際版本。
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

/// 包裝 Core Location 的 CLMonitor。iOS 同一個名稱只能開一個 monitor，所以只開一次並一直保留。
private actor BeaconMonitor {
    private static let name = "MachineBeacon"

    private let beacon: MachineBeacon
    private var opening: Task<CLMonitor, Never>?
    /// 要持有「永遠」權限的 session，iOS 才會在 app 關閉時回報 iBeacon。
    private var session: CLServiceSession?

    init(beacon: MachineBeacon) {
        self.beacon = beacon
    }

    /// 開始偵測，並把進入、離開範圍的事件交給 report，直到被取消。
    func watch(_ report: @Sendable (BeaconEvent) -> Void) async {
        if session == nil { session = CLServiceSession(authorization: .always) }
        let monitor = await open()
        // 已經在偵測就不要重新加入，否則會忘記使用者是否已經在販賣機旁。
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
            // 事件串流結束，直到 app 再次開始偵測前都不會再回報。
        }
    }

    /// 停止偵測，app 關閉時也不再偵測。
    func stop() async {
        let monitor = await open()
        // 執行到這裡前，使用者又打開了通知。
        guard !Task.isCancelled else { return }
        // 要在下一個 await 之前結束 session，因為等待期間 `watch` 可能執行並建立新的 session。
        session?.invalidate()
        session = nil
        await monitor.remove(Self.name)
    }

    /// 目前的位置權限。
    func authorization() -> LocationAccess {
        switch CLLocationManager().authorizationStatus {
        case .notDetermined: .notDetermined
        case .authorizedAlways: .always
        case .authorizedWhenInUse: .whenInUse
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    /// 取得 monitor，第一次呼叫時才建立。
    private func open() async -> CLMonitor {
        if let opening { return await opening.value }
        let task = Task { await CLMonitor(Self.name) }
        opening = task
        return await task.value
    }

    /// 是否已經在偵測同一個 iBeacon。
    ///
    /// iOS 會跨啟動記住偵測條件；UUID、major、minor 不同的舊條件要換掉。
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
