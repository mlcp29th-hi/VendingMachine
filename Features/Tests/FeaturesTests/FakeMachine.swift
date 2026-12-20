// 測試共用的工具：假的販賣機端連線，以及等待非同步結果的輔助函式。

import ComposableArchitecture
import Foundation

@testable import Features

/// 假的販賣機端：記錄收到的指令，只在測試要求時才回覆。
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

    /// 販賣機送出一段資料給 app。
    func reply(_ text: String) {
        packets.yield(Data(text.utf8))
    }

    /// 模擬連線中斷。
    func dropConnection() {
        packets.finish()
    }
}

/// 等到條件成立；約 1 秒後放棄，讓測試可以失敗而不是卡住。
func eventually(
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () -> Bool
) async {
    for _ in 0..<1000 where !condition() {
        try? await Task.sleep(for: .milliseconds(1))
    }
}

/// 讓其他工作有時間執行，之後才檢查某件事「沒有」發生。
func settle() async {
    try? await Task.sleep(for: .milliseconds(50))
}

extension TestClock<Duration> {
    /// 是否還有工作在這個時鐘上等待。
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
