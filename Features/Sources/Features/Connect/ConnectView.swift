import ComposableArchitecture
import SwiftUI

struct ConnectView: View {
    let store: StoreOf<ConnectFeature>

    var body: some View {
        NavigationStack {
            List {
                if let notice = store.notice {
                    Label(notice.message, systemImage: "exclamationmark.triangle")
                }
                Section {
                    ForEach(store.machines) { machine in
                        Button {
                            store.send(.machineTapped(machine.id))
                        } label: {
                            LabeledContent(machine.displayName) {
                                if store.connectingID == machine.id { ProgressView() }
                            }
                        }
                        .disabled(store.connectingID != nil)
                    }
                } header: {
                    HStack {
                        Text("Nearby machines")
                        Spacer()
                        ProgressView()
                    }
                } footer: {
                    if let hint = store.searchHint { Text(hint) }
                }
            }
            .overlay {
                if let message = store.problemMessage {
                    ContentUnavailableView(
                        "Bluetooth unavailable",
                        systemImage: "antenna.radiowaves.left.and.right.slash",
                        description: Text(message)
                    )
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Vending Machine")
        }
        .task { await store.send(.task).finish() }
    }
}

#Preview {
    ConnectView(store: Store(initialState: ConnectFeature.State()) {
        ConnectFeature()
    } withDependencies: {
        $0.machineClient.scan = {
            AsyncStream {
                $0.yield(.machines([
                    DiscoveredMachine(id: UUID(), name: "HMSoft"),
                    DiscoveredMachine(id: UUID(), name: nil),
                ]))
            }
        }
    })
}

#Preview("Bluetooth is off") {
    ConnectView(store: Store(initialState: ConnectFeature.State(problem: .poweredOff)) {
        EmptyReducer()
    })
}
