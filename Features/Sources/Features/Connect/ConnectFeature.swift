// 連線畫面的邏輯：掃描附近的販賣機、連到使用者選的那台、說明藍牙問題和斷線原因，
// 以及點走近通知後自動尋找並連線到指定的販賣機。

import ComposableArchitecture

/// 找出附近的販賣機，並連到使用者選的那台。
@Reducer
struct ConnectFeature {
    @ObservableState
    struct State: Equatable {
        var machines: [DiscoveredMachine] = []
        var problem: BluetoothProblem?
        var connectingID: DiscoveredMachine.ID?
        var notice: Notice?
        /// 一找到就要自動連線的販賣機名稱。
        var target: String?
        @Presents var alertSettings: AlertSettingsFeature.State?

        fileprivate var listedTarget: DiscoveredMachine? {
            guard let target else { return nil }
            return machines.first { $0.name == target }
        }

        /// 藍牙無法使用時，告訴使用者原因。
        var problemMessage: String? {
            switch problem {
            case .poweredOff: "Turn on Bluetooth to find vending machines."
            case .unauthorized: "Allow Bluetooth access in Settings to find vending machines."
            case .unsupported: "This device does not support Bluetooth."
            case nil: nil
            }
        }

        /// 提示找不到的販賣機可能正被別人使用。
        ///
        /// 販賣機被別的手機連著時就掃描不到，app 無法分辨這種情況和販賣機沒開機或不在範圍內。
        var searchHint: String? {
            problem == nil ? "Don't see your machine? Someone else may be using it." : nil
        }
    }

    /// 回到連線畫面時要顯示的說明，例如為什麼斷線。
    enum Notice: Equatable {
        case connectionFailed
        case connectionLost
        case connectionLostDuringPurchase
        /// 找不到通知裡的那台販賣機。
        case machineNotFound(name: String)
        case releasedWhenIdle
        /// 一併顯示商品畫面最後一次購買的結果，因為使用者可能沒看到。
        case releasedInBackground(purchaseMessage: String?)

        var message: String {
            switch self {
            case .connectionFailed: "Could not connect. Try again."
            case .connectionLost: "Connection to the machine was lost."
            case .connectionLostDuringPurchase:
                "Connection lost during a purchase. It may have gone through. "
                    + "Log in again and check your balance."
            case let .machineNotFound(name): "\(name) was not found. Someone else may be using it."
            case .releasedWhenIdle: "Disconnected because the login screen was not used."
            case let .releasedInBackground(purchaseMessage):
                [purchaseMessage, "Disconnected because you left the app."]
                    .compactMap(\.self)
                    .joined(separator: " ")
            }
        }
    }

    @CasePathable
    enum Delegate: Equatable {
        /// 販賣機已經可以接收指令。
        case connected
        case alertsSwitched(on: Bool)
    }

    enum Action {
        case task
        /// 尋找這個名稱的販賣機，找到就直接連線，不用再點一次。
        case lookFor(name: String)
        case targetNotFound
        case stopLooking
        case scanUpdated(ScanUpdate)
        case machineTapped(DiscoveredMachine.ID)
        case connected
        case connectionFailed
        case alertSettingsTapped
        case alertSettings(PresentationAction<AlertSettingsFeature.Action>)
        case delegate(Delegate)
    }

    private enum CancelID { case connecting, looking }

    /// 連線逾時。藍牙本身不會放棄連線，所以要自己限制時間。
    private static let connectionTimeout = Duration.seconds(10)

    /// 點通知後尋找販賣機的時間上限。
    private static let searchLimit = Duration.seconds(10)

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.machineClient) private var machineClient

    /// 處理掃描結果、使用者點選、連線成功或失敗，以及通知設定畫面的開關。
    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .run { send in
                    for await update in machineClient.scan() {
                        await send(.scanUpdated(update))
                    }
                }

            case let .scanUpdated(.machines(machines)):
                state.machines = machines
                state.problem = nil
                guard let machine = state.listedTarget else { return .none }
                return connect(&state, to: machine.id)

            case let .scanUpdated(.unavailable(problem)):
                state.machines = []
                state.problem = problem
                return stopLooking(&state)

            case let .machineTapped(id):
                return connect(&state, to: id)

            case let .lookFor(name):
                guard state.connectingID == nil else { return .none }
                state.alertSettings = nil
                // 藍牙之後才打開時，不能突然自己連線。
                guard state.problem == nil else { return .none }
                state.target = name
                state.notice = nil
                // 販賣機已經在清單上，就不用等，直接連線。
                if let machine = state.listedTarget { return connect(&state, to: machine.id) }
                return .run { send in
                    try await clock.sleep(for: Self.searchLimit)
                    await send(.targetNotFound)
                }
                .cancellable(id: CancelID.looking, cancelInFlight: true)

            case .targetNotFound:
                guard let target = state.target else { return .none }
                state.target = nil
                state.notice = .machineNotFound(name: target)
                return .none

            case .stopLooking:
                return stopLooking(&state)

            case .connected:
                return .merge(
                    .cancel(id: CancelID.connecting),
                    .send(.delegate(.connected))
                )

            case .connectionFailed:
                state.connectingID = nil
                state.notice = .connectionFailed
                return .cancel(id: CancelID.connecting)

            case .alertSettingsTapped:
                state.alertSettings = AlertSettingsFeature.State()
                return .none

            case let .alertSettings(.presented(.delegate(.alertsSwitched(on)))):
                return .send(.delegate(.alertsSwitched(on: on)))

            case .alertSettings, .delegate:
                return .none
            }
        }
        .ifLet(\.$alertSettings, action: \.alertSettings) { AlertSettingsFeature() }
    }
}

extension ConnectFeature {
    /// 連到指定的販賣機。正在連另一台時會忽略。
    private func connect(_ state: inout State, to id: DiscoveredMachine.ID) -> Effect<Action> {
        guard state.connectingID == nil else { return .none }
        state.connectingID = id
        state.notice = nil
        return .merge(
            stopLooking(&state),
            connecting(to: id)
        )
    }

    /// 開始連線，同時計時，逾時就當作連線失敗。
    private func connecting(to id: DiscoveredMachine.ID) -> Effect<Action> {
        .merge(
            .run { send in
                try await machineClient.connect(id: id)
                await send(.connected)
            } catch: { _, send in
                await send(.connectionFailed)
            },
            .run { send in
                try await clock.sleep(for: Self.connectionTimeout)
                await send(.connectionFailed)
            }
        )
        .cancellable(id: CancelID.connecting)
    }

    /// 停止尋找通知裡的販賣機。
    private func stopLooking(_ state: inout State) -> Effect<Action> {
        state.target = nil
        return .cancel(id: CancelID.looking)
    }
}
