// 販賣機的 4 個商品和價格。價格寫死在韌體裡，這裡要保持一致。

/// 販賣機販售的商品。
struct Item: Equatable, Identifiable {
    let id: Int
    let price: Int

    static let all = [
        Item(id: 1, price: 20),
        Item(id: 2, price: 20),
        Item(id: 3, price: 10),
        Item(id: 4, price: 10),
    ]
}
