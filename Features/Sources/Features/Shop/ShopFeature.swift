// 商品畫面的邏輯：顯示帳戶餘額並定時更新、購買商品、顯示出貨和退款結果、登出。

import ComposableArchitecture

/// 顯示已登入的帳戶，以及它可以購買的商品。
@Reducer
struct ShopFeature {
    /// 最後一次購買的狀態，用來告訴使用者結果。
    enum Purchase: Equatable {
        /// 已送出，等販賣機接受。
        case buying(Item.ID)
        /// 已付款，販賣機正在出貨。
        case dispensing(Item.ID)
        /// 無法出貨，販賣機已退款。
        case refunded(Item.ID)
        case busy
        case notEnoughMoney
    }

    @ObservableState
    struct State: Equatable {
        var name: String
        var balance: Int
        var purchase: Purchase?

        /// 是否有購買正在進行（等回覆或出貨中）。
        var isPurchaseInProgress: Bool {
            switch purchase {
            case .buying, .dispensing: true
            case .refunded, .busy, .notEnoughMoney, nil: false
            }
        }

        /// 餘額夠，而且沒有其他購買在進行時，才能購買這個商品。
        func canBuy(_ item: Item) -> Bool {
            item.price <= balance && !isPurchaseInProgress
        }

        /// 要顯示給使用者的購買結果。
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

        /// 餘額買得起的商品。
        var availableItems: [Item] { Item.all.filter { $0.price <= balance } }

        /// 提示怎麼加值，因為 app 本身不能儲值。
        var hint: String {
            balance == 0
                ? "Insert coins at the machine to add money."
                : "Insert coins at the machine to add more money."
        }
    }

    enum CancelID { case balanceChecks, dispensing }

    /// 查詢餘額的間隔。在販賣機投幣或購買時，販賣機不會主動通知 app，所以要定時查詢。
    private static let checkInterval = Duration.seconds(2)

    /// 出貨訊息顯示的時間，比販賣機出貨的約 3.2 秒稍長。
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

    /// 處理定時查詢餘額、購買的各種結果、退款和登出。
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
                // 這個餘額是在購買前查詢的，可能會蓋掉購買後較新的餘額，所以忽略。
                if case .buying = state.purchase { return .none }
                state.balance = balance
                return .none

            case .logoutTapped:
                return .run { send in
                    do {
                        try await machineClient.logout()
                    } catch MachineError.disconnected {
                        return  // 連線中斷的事件會帶使用者回到連線畫面。
                    } catch {
                        // 被拒絕代表販賣機已經登出這個使用者，結果和預期相同。
                    }
                    await send(.logoutFinished)
                }

            case .logoutFinished:
                return .send(.delegate(.loggedOut))

            case .balanceCheckFailed(.refused):
                // 只有已登出時販賣機才會拒絕 `BAL`：販賣機 2 分鐘沒操作就會自動登出。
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
                // 退款通知和購買的回覆從不同管道送來，哪個先到都有可能。
                // 已經退款的話，`purchaseAccepted` 會忽略晚到的購買回覆。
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
                // 餘額不足和已被登出時，販賣機的回覆一樣，所以再查一次餘額來分辨。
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
                // 連線中斷由連線事件處理，它需要知道購買還在等回覆，所以這裡不改狀態。
                return .none

            case .balanceCheckFailed, .delegate:
                // 連線中斷改由連線事件處理。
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
