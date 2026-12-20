// 販賣機 HM-10 模組廣播的 iBeacon 設定，以及它對應的藍牙名稱。

import Foundation

/// 販賣機藍牙模組廣播的 iBeacon。
///
/// iOS 不會說 iBeacon 屬於哪個藍牙裝置，所以用名稱把兩者對應起來。
struct MachineBeacon: Equatable, Sendable {
    var uuid: UUID
    var major: UInt16
    var minor: UInt16
    /// 同一個模組在 app 掃描販賣機時顯示的名稱。
    var machineName: String

    /// 名稱為 VM-07 的販賣機。設定值必須和販賣機 HM-10 模組裡存的設定一致。
    static let vm07 = Self(
        uuid: UUID(uuidString: "3C9E53E4-B939-4C38-B038-76107808290A")!,
        major: 1,
        minor: 7,
        machineName: "VM-07"
    )
}
