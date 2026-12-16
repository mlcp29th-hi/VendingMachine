/// An item the machine sells. The prices are fixed in the machine's firmware.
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
