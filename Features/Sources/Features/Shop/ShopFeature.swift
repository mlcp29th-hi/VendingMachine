import ComposableArchitecture

/// Shows the logged-in account and the items it can buy.
@Reducer
struct ShopFeature {
    @ObservableState
    struct State: Equatable {
        var name: String
        var balance: Int

        /// The items the balance can pay for.
        var availableItems: [Item] { Item.all.filter { $0.price <= balance } }

        /// How to add money, since the app cannot.
        var hint: String {
            balance == 0
                ? "Insert coins at the machine to add money."
                : "Insert coins at the machine to add more money."
        }
    }

    enum CancelID { case balanceChecks }

    /// The machine does not announce coins inserted or purchases made at the machine.
    private static let checkInterval = Duration.seconds(2)

    enum Action {
        case task
        case balanceChecked(Int)
    }

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .run { send in
                    for await _ in clock.timer(interval: Self.checkInterval) {
                        if let balance = try? await machineClient.balance() {
                            await send(.balanceChecked(balance))
                        }
                    }
                }
                .cancellable(id: CancelID.balanceChecks, cancelInFlight: true)

            case let .balanceChecked(balance):
                state.balance = balance
                return .none
            }
        }
    }
}
