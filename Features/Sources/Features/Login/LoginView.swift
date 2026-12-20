// 登入畫面：輸入名稱和 PIN 後登入或註冊，也可以中斷連線回到連線畫面。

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
                if let message = store.message {
                    Label(message, systemImage: "exclamationmark.triangle")
                }
                Section {
                    Button("Log In") { store.send(.loginTapped) }
                        .disabled(!store.canSubmit)
                    Button("Register") { store.send(.registerTapped) }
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
        .task { await store.send(.task).finish() }
    }
}

#Preview {
    LoginView(store: Store(initialState: LoginFeature.State(name: "ALICE", pin: "1234")) {
        LoginFeature()
    })
}
