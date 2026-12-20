// 操作販賣機時可能發生的錯誤。

/// 販賣機拒絕指令，或連線出了問題。
enum MachineError: Error, Equatable {
    /// 販賣機回覆 `ERR`：名稱或 PIN 錯誤、沒登入、餘額不足等。
    case refused
    /// 註冊的名稱已被使用。
    case nameTaken
    /// 販賣機的帳戶已滿。
    case full
    /// 販賣機正在出貨。
    case busy
    /// 無法連上販賣機。
    case connectionFailed
    /// 連線已中斷，或回覆缺漏、不符。
    case disconnected
}
