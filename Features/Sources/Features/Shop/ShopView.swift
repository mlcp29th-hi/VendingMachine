import ComposableArchitecture
import SwiftUI

struct ShopView: View {
    let store: StoreOf<ShopFeature>

    var body: some View {
        NavigationStack {
            List {
                LabeledContent("Balance", value: "$\(store.balance)")
            }
            .navigationTitle(store.name)
        }
    }
}

#Preview {
    ShopView(store: Store(initialState: ShopFeature.State(name: "ALICE", balance: 50)) {
        ShopFeature()
    })
}
