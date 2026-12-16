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
                // Also occurs for Control Center and incoming calls, without leaving the app.
                case .inactive: break
                @unknown default: break
                }
            }
    }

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
