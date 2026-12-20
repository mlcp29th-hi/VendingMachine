// 和一台販賣機之間收發原始位元組的管道。實際由藍牙提供，測試時換成假的。

import Foundation

/// 和一台已連線的販賣機收發原始位元組。
struct MachineTransport: Sendable {
    /// 送出資料。
    var send: @Sendable (Data) -> Void
    /// 販賣機送來的封包，斷線時結束。
    var received: AsyncStream<Data>
    /// 中斷連線。
    var disconnect: @Sendable () -> Void
}
