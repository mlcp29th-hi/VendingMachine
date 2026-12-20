// App 的根畫面：依照 AppFeature 的狀態顯示連線、登入或商品畫面，
// 並把 app 進入背景、回到前景的事件告訴 reducer。

import ComposableArchitecture
import SwiftUI

struct AppView: View {
    let store: StoreOf<AppFeature>

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        screen
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: store.send(.enteredBackground)
                case .active: store.send(.becameActive)
                // 拉下控制中心或來電時也會出現，但使用者沒有離開 app，所以不處理。
                case .inactive: break
                @unknown default: break
                }
            }
    }

    /// 目前狀態對應的畫面。
    @ViewBuilder private var screen: some View {
        switch store.state {
        case .connect:
            if let store = store.scope(\.connect, action: \.connect) {
                ConnectView(store: store)
            }
        case .login:
            if let store = store.scope(\.login, action: \.login) {
                LoginView(store: store)
            }
        case .shop:
            if let store = store.scope(\.shop, action: \.shop) {
                ShopView(store: store)
            }
        }
    }
}
