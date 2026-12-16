import ComposableArchitecture
import SwiftUI

@main
struct VendingMachineApp: App {
    private let store: StoreOf<AppFeature>

    /// Runs even when iOS starts the app in the background, where no view may ever appear.
    init() {
        NotificationTaps.shared.startReceiving()
        store = Store(initialState: AppFeature.State()) {
            AppFeature()
        }
        store.send(.appLaunched)
    }

    var body: some Scene {
        WindowGroup {
            AppView(store: store)
        }
    }
}
