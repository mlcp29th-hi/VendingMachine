// app 的進入點：建立最上層的 store，並在啟動時開始接收通知點擊和偵測 iBeacon。

import ComposableArchitecture
import SwiftUI

@main
struct VendingMachineApp: App {
    private let store: StoreOf<AppFeature>

    /// 在這裡啟動，而不是等畫面出現，因為 iOS 在背景啟動 app 時可能永遠不會顯示畫面。
    init() {
        NotificationTaps.shared.startReceiving()
        store = Store(initialState: AppFeature.State()) {
            AppFeature()
        }
        store.send(.appLaunched)
    }

    var body: some Scene {
        WindowGroup {
            AppView(store: store)
        }
    }
}
