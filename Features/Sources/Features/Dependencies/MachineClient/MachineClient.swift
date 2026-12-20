// 操作販賣機的介面：掃描、連線、斷線、註冊、登入、查餘額、購買、登出。
// 實機用藍牙，模擬器和預覽用模擬販賣機，測試時換成假的。

import ComposableArchitecture
import Foundation

/// 透過藍牙操作販賣機。
///
/// 回傳 `Int` 的指令回傳的是帳戶的新餘額；失敗時丟出 `MachineError`。
@DependencyClient
struct MachineClient: Sendable {
    var scan: @Sendable () -> AsyncStream<ScanUpdate> = { .finished }
    var connect: @Sendable (_ id: DiscoveredMachine.ID) async throws -> Void
    var disconnect: @Sendable () async -> Void
    var events: @Sendable () -> AsyncStream<MachineEvent> = { .finished }
    var register: @Sendable (_ name: String, _ pin: String) async throws -> Int
    var login: @Sendable (_ name: String, _ pin: String) async throws -> Int
    var balance: @Sendable () async throws -> Int
    var buy: @Sendable (_ item: Int) async throws -> Int
    var logout: @Sendable () async throws -> Void
}

extension MachineClient: DependencyKey {
    static let previewValue = Self.simulated(
        latency: .milliseconds(300),
        dispensingTime: .milliseconds(3200),
        refundDelay: .milliseconds(800)
    )

    // 模擬器沒有藍牙，所以改用模擬販賣機。
    static let liveValue: MachineClient = {
        #if targetEnvironment(simulator)
        previewValue
        #else
        .live()
        #endif
    }()

    static let testValue = Self()
}

extension DependencyValues {
    var machineClient: MachineClient {
        get { self[MachineClient.self] }
        set { self[MachineClient.self] = newValue }
    }
}

/// 掃描到的販賣機。
struct DiscoveredMachine: Equatable, Identifiable {
    let id: UUID
    var name: String?

    /// 清單上顯示的名稱；沒有名稱時顯示「Unnamed machine」。
    var displayName: String {
        guard let name, !name.isEmpty else { return "Unnamed machine" }
        return name
    }
}

/// 掃描的結果：找到的販賣機，或藍牙無法使用。
enum ScanUpdate: Equatable {
    case machines([DiscoveredMachine])
    case unavailable(BluetoothProblem)
}

/// 藍牙無法使用的原因：關閉、沒有權限、裝置不支援。
enum BluetoothProblem: Equatable {
    case poweredOff
    case unauthorized
    case unsupported
}
