import ComposableArchitecture
import SwiftUI

struct ConnectView: View {
    let store: StoreOf<ConnectFeature>

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.machines) { machine in
                        Text(machine.displayName)
                    }
                } header: {
                    HStack {
                        Text("Nearby machines")
                        Spacer()
                        ProgressView()
                    }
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
