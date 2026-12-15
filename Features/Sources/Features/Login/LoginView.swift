import ComposableArchitecture
import SwiftUI

struct LoginView: View {
    let store: StoreOf<LoginFeature>

    var body: some View {
        NavigationStack {
            Form {}
                .navigationTitle("Log In")
        }
    }
}
