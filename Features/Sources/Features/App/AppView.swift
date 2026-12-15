import ComposableArchitecture
import SwiftUI

struct AppView: View {
    let store: StoreOf<AppFeature>

    var body: some View {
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
