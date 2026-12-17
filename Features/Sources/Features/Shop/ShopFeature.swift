import ComposableArchitecture

/// Shows the logged-in account and the items it can buy.
@Reducer
struct ShopFeature {
    /// What the user is told about their latest purchase.
    enum Purchase: Equatable {
        /// Sent, and waiting for the machine to accept it.
        case buying(Item.ID)
        /// Paid, and the machine is dispensing it.
        case dispensing(Item.ID)
        /// The item could not be dispensed, and the machine gave the money back.
        case refunded(Item.ID)
        case busy
        case notEnoughMoney
    }

    @ObservableState
    struct State: Equatable {
        var name: String
        var balance: Int
        var purchase: Purchase?

        var isPurchaseInProgress: Bool {
            switch purchase {
            case .buying, .dispensing: true
            case .refunded, .busy, .notEnoughMoney, nil: false
            }
        }

        /// Affordable, and no other purchase is under way.
        func canBuy(_ item: Item) -> Bool {
            item.price <= balance && !isPurchaseInProgress
        }

        var purchaseMessage: String? {
            switch purchase {
            case let .buying(item): "Buying item \(item)…"
            case let .dispensing(item): "Item \(item) is being dispensed."
            case let .refunded(item): "Item \(item) could not be dispensed. Your money was refunded."
            case .busy: "The machine is busy. Try again."
            case .notEnoughMoney: "Not enough money."
            case nil: nil
            }
        }

        /// The items the balance can pay for.
        var availableItems: [Item] { Item.all.filter { $0.price <= balance } }

        /// How to add money, since the app cannot.
        var hint: String {
            balance == 0
                ? "Insert coins at the machine to add money."
                : "Insert coins at the machine to add more money."
        }
    }

    enum CancelID { case balanceChecks, dispensing }

    /// The machine does not announce coins inserted or purchases made at the machine.
    private static let checkInterval = Duration.seconds(2)

    /// A little longer than the machine's dispensing time of about 3.2 seconds.
    private static let dispensingMessageDuration = Duration.seconds(4)

    @CasePathable
    enum Delegate: Equatable {
        case loggedOut
        case machineLoggedOut
    }

    enum Action {
        case task
        case balanceChecked(Int)
        case balanceCheckFailed(MachineError)
        case itemTapped(Item.ID)
        case purchaseAccepted(item: Item.ID, balance: Int)
        case purchaseFailed(MachineError)
        case dispensingFinished
        case refunded(balance: Int)
        case refusalExplained(balance: Int)
        case logoutTapped
        case logoutFinished
        case delegate(Delegate)
    }

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient
    @Dependency(\.soundClient) private var soundClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .run { send in
                    for await _ in clock.timer(interval: Self.checkInterval) {
                        do {
                            await send(.balanceChecked(try await machineClient.balance()))
                        } catch let error as MachineError {
                            await send(.balanceCheckFailed(error))
                        } catch {
                            return
                        }
                    }
                }
                .cancellable(id: CancelID.balanceChecks, cancelInFlight: true)

            case let .balanceChecked(balance):
                // It was requested before the purchase, so it could replace the newer balance.
                if case .buying = state.purchase { return .none }
                state.balance = balance
                return .none

            case .logoutTapped:
                return .run { send in
                    do {
                        try await machineClient.logout()
                    } catch MachineError.disconnected {
                        return  // The connection event takes the user back to the connection screen.
                    } catch {
                        // Refused means the machine already logged the user out, as intended.
                    }
                    await send(.logoutFinished)
                }

            case .logoutFinished:
                return .send(.delegate(.loggedOut))

            case .balanceCheckFailed(.refused):
                // Only a logged-out machine refuses `BAL`: it logs out after 2 idle minutes.
                return .send(.delegate(.machineLoggedOut))

            case let .itemTapped(id):
                guard let item = Item.all.first(where: { $0.id == id }), state.canBuy(item)
                else { return .none }
                state.purchase = .buying(id)
                return .run { send in
                    do {
                        await send(.purchaseAccepted(item: id, balance: try await machineClient.buy(item: id)))
                    } catch let error as MachineError {
                        await send(.purchaseFailed(error))
                    } catch {
                        return
                    }
                }

            case let .purchaseAccepted(item, balance):
                guard state.purchase == .buying(item) else { return .none }
                state.balance = balance
                state.purchase = .dispensing(item)
                return .run { send in
                    try await clock.sleep(for: Self.dispensingMessageDuration)
                    await send(.dispensingFinished)
                }
                .cancellable(id: CancelID.dispensing, cancelInFlight: true)

            case .dispensingFinished:
                if case .dispensing = state.purchase { state.purchase = nil }
                return .none

            case let .refunded(balance):
                // The refund and the purchase's reply come from different sources, so either can
                // arrive first. `purchaseAccepted` ignores its reply once the purchase is refunded.
                state.balance = balance
                switch state.purchase {
                case let .buying(item), let .dispensing(item): state.purchase = .refunded(item)
                case .refunded, .busy, .notEnoughMoney, nil: break
                }
                return .cancel(id: CancelID.dispensing)

            case .purchaseFailed(.busy):
                state.purchase = .busy
                return .none

            case .purchaseFailed(.refused):
                // The machine gives the same reply for a low balance as for a logged-out user,
                // so the balance tells them apart.
                state.purchase = nil
                return .run { send in
                    do {
                        await send(.refusalExplained(balance: try await machineClient.balance()))
                    } catch let error as MachineError {
                        await send(.balanceCheckFailed(error))
                    } catch {
                        return
                    }
                }

            case let .refusalExplained(balance):
                state.balance = balance
                state.purchase = .notEnoughMoney
                return .none

            case .purchaseFailed:
                // A lost connection is reported by the connection event, which needs to see
                // that the purchase was left waiting.
                return .none

            case .balanceCheckFailed, .delegate:
                // A lost connection is reported by the connection event instead.
                return .none
            }
        }
        .onChange(of: \.balance) { oldBalance, state in
            // Money arrived: coins at the machine, or a refund.
            guard state.balance > oldBalance else { return .none }
            return .run { _ in await soundClient.playCoin() }
        }
    }
}
