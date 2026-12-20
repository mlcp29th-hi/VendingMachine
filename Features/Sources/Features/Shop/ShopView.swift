// 商品畫面：顯示餘額、加值提示、購買結果和 4 個商品，買不起的商品不能按。

import ComposableArchitecture
import SwiftUI

struct ShopView: View {
    let store: StoreOf<ShopFeature>

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Balance", value: "$\(store.balance)")
                } footer: {
                    Text(store.hint)
                }
                if let message = store.purchaseMessage {
                    Section { Label(message, systemImage: "shippingbox") }
                }
                Section("Items") {
                    ForEach(Item.all) { item in
                        Button {
                            store.send(.itemTapped(item.id))
                        } label: {
                            LabeledContent("Item \(item.id)", value: "$\(item.price)")
                        }
                        .disabled(!store.state.canBuy(item))
                    }
                }
            }
            .navigationTitle(store.name)
            .toolbar {
                Button("Log Out") { store.send(.logoutTapped) }
            }
            .task { await store.send(.task).finish() }
        }
    }
}

#Preview("No money") {
    ShopView(store: Store(initialState: ShopFeature.State(name: "BOB", balance: 0)) {
        ShopFeature()
    })
}

#Preview("$10") {
    ShopView(store: Store(initialState: ShopFeature.State(name: "ALICE", balance: 10)) {
        ShopFeature()
    })
}
