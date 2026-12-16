import ComposableArchitecture
import SwiftUI

struct AlertSettingsView: View {
    @Bindable var store: StoreOf<AlertSettingsFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(
                        "Nearby machine alerts",
                        isOn: $store.alertsAreOn.sending(\.alertsSwitched)
                    )
                } footer: {
                    Text("Get a notification when you arrive at a vending machine, even when the app is closed.")
                }
                if let message = store.permissionMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
                Section {
                    Picker("Repeat", selection: $store.repeatLimit.sending(\.repeatLimitChosen)) {
                        ForEach(RepeatLimit.allCases, id: \.self) { limit in
                            Text(limit.label).tag(limit)
                        }
                    }
                    .disabled(!store.alertsAreOn)
                } footer: {
                    Text("How long to wait after an alert or a visit before alerting you again.")
                }
            }
            .navigationTitle("Alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
        .task { await store.send(.checkPermissions).finish() }
    }
}

extension RepeatLimit {
    fileprivate var label: LocalizedStringKey {
        switch self {
        case .thirtyMinutes: "After 30 minutes"
        case .oneMinute: "After 1 minute"
        case .noLimit: "Every time"
        }
    }
}

#Preview {
    AlertSettingsView(store: Store(initialState: AlertSettingsFeature.State()) {
        AlertSettingsFeature()
    })
}
