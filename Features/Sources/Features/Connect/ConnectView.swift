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
