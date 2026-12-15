import ComposableArchitecture
import Testing

@testable import Features

@MainActor
struct AppFeatureTests {
    @Test func wiring() {
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        }
        #expect(store.state == AppFeature.State())
    }
}
