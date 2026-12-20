// 登入畫面的邏輯：用名稱和 PIN 登入或註冊，顯示失敗原因，
// 30 秒沒有操作就斷線，讓其他人可以使用販賣機。

import ComposableArchitecture

/// 在已連線的販賣機上登入或註冊帳戶。
@Reducer
struct LoginFeature {
    @ObservableState
    struct State: Equatable {
        var name = ""
        var pin = ""
        var isWorking = false
        var message: String?

        /// 名稱和 PIN 格式正確、且沒有請求在進行中時，才能登入或註冊。
        var canSubmit: Bool {
            Credentials.isValidName(name) && Credentials.isValidPIN(pin) && !isWorking
        }
    }

    @CasePathable
    enum Delegate: Equatable {
        case disconnectRequested
        case authenticated(name: String, balance: Int)
        /// 使用者一段時間沒有輸入，應該把販賣機讓給其他人。
        case idleTimedOut
    }

    enum Action: BindableAction {
        case task
        case binding(BindingAction<State>)
        case loginTapped
        case registerTapped
        case loggedIn(balance: Int)
        case failed(MachineError)
        case disconnectTapped
        case delegate(Delegate)
    }

    enum CancelID { case idleTimer }

    /// 沒有任何輸入時，這個畫面最多佔用販賣機多久。
    private static let idleLimit = Duration.seconds(30)

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

    /// 處理輸入、登入和註冊的結果，並在每次輸入後重新計算閒置時間。
    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .task, .binding:
                return restartIdleTimer(state)

            case .loginTapped:
                return submit(&state) { name, pin in try await machineClient.login(name: name, pin: pin) }

            case .registerTapped:
                return submit(&state) { name, pin in
                    try await machineClient.register(name: name, pin: pin)
                }

            case let .loggedIn(balance):
                // 不用清除 `isWorking`：這個畫面接著會換成商品畫面。
                return .send(.delegate(.authenticated(name: state.name.uppercased(), balance: balance)))

            case .failed(.disconnected):
                // 連線中斷的事件會帶使用者回到連線畫面，這裡不用處理。
                return .none

            case let .failed(error):
                state.isWorking = false
                state.message = switch error {
                case .nameTaken: "That name is already in use."
                case .full: "The machine cannot hold more accounts."
                default: "Wrong name or PIN."
                }
                return restartIdleTimer(state)

            case .disconnectTapped:
                return .send(.delegate(.disconnectRequested))

            case .delegate:
                return .none
            }
        }
    }
}

extension LoginFeature {
    /// 重新開始閒置計時，時間到就要求斷線。
    ///
    /// 請求進行中時不計時，避免等待中的請求被中途切斷。
    private func restartIdleTimer(_ state: State) -> Effect<Action> {
        guard !state.isWorking else { return .none }
        return .run { send in
            try await clock.sleep(for: Self.idleLimit)
            await send(.delegate(.idleTimedOut))
        }
        .cancellable(id: CancelID.idleTimer, cancelInFlight: true)
    }

    /// 送出登入或註冊請求，成功時回傳帳戶餘額。已有請求在進行中時會忽略。
    private func submit(
        _ state: inout State,
        _ request: @escaping @Sendable (_ name: String, _ pin: String) async throws -> Int
    ) -> Effect<Action> {
        guard state.canSubmit else { return .none }
        state.isWorking = true
        state.message = nil
        let (name, pin) = (state.name, state.pin)
        return .merge(
            .cancel(id: CancelID.idleTimer),
            .run { send in
                await send(.loggedIn(balance: try await request(name, pin)))
            } catch: { error, send in
                await send(.failed(error as? MachineError ?? .refused))
            }
        )
    }
}
