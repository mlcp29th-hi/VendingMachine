// 走近通知的設定和紀錄，存在 UserDefaults，app 重新啟動後仍保留。

import ComposableArchitecture
import Foundation

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// 使用者是否打開走近通知。
    static var alertsAreOn: Self { Self[.appStorage("alertsAreOn"), default: false] }
}

extension SharedKey where Self == AppStorageKey<RepeatLimit>.Default {
    /// 重複通知的間隔，預設 30 分鐘。
    static var alertRepeatLimit: Self {
        Self[.appStorage("alertRepeatLimit"), default: .thirtyMinutes]
    }
}

extension SharedKey where Self == AppStorageKey<Date?>.Default {
    /// 上次發出通知，或上次連線開始或結束的時間。
    static var alertsQuietSince: Self { Self[.appStorage("alertsQuietSince"), default: nil] }
}
