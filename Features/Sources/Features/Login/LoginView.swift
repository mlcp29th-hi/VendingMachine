import ComposableArchitecture
import SwiftUI

struct LoginView: View {
    @Bindable var store: StoreOf<LoginFeature>

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $store.name)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    SecureField("PIN", text: $store.pin)
                        .keyboardType(.numberPad)
                } footer: {
                    Text("A name has 1 to 8 letters or digits. A PIN has 4 digits.")
                }
                Section {
                    Button("Log In") {}
                        .disabled(!store.canSubmit)
                    Button("Register") {}
                        .disabled(!store.canSubmit)
                }
                Section {
                    Button("Disconnect", role: .destructive) {
                        store.send(.disconnectTapped)
                    }
                }
            }
            .navigationTitle("Log In")
        }
    }
}

#Preview {
    LoginView(store: Store(initialState: LoginFeature.State(name: "ALICE", pin: "1234")) {
        LoginFeature()
    })
}
