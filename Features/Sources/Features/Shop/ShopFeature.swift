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

    @CasePathable
    enum Delegate: Equatable {
        case loggedOut
        case machineLoggedOut
    }

    enum Action {
        case task
        case balanceChecked(Int)
        case balanceCheckFailed(MachineError)
        case logoutTapped
        case logoutFinished
        case delegate(Delegate)
    }

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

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

            case .balanceCheckFailed, .delegate:
                // A lost connection is reported by the connection event instead.
                return .none
            }
        }
    }
}
