import ComposableArchitecture
import SwiftUI

@main
struct VendingMachineApp: App {
    var body: some Scene {
        WindowGroup {
            AppView(store: Store(initialState: AppFeature.State()) {
                AppFeature()
            })
        }
    }
}
