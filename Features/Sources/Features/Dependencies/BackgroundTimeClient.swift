import ComposableArchitecture
import UIKit

/// Keeps the app running for a short time after the user leaves it.
@DependencyClient
struct BackgroundTimeClient: Sendable {
    /// Runs the operation, and asks iOS not to suspend the app until it ends.
    var hold: @Sendable (_ operation: @escaping @Sendable () async -> Void) async -> Void
}

extension BackgroundTimeClient: DependencyKey {
    static let previewValue = Self(hold: { operation in await operation() })

    static let liveValue = Self(hold: { operation in
        let task = await BackgroundTask.begin()
        await operation()
        await task.end()
    })

    static let testValue = Self()
}

extension DependencyValues {
    var backgroundTime: BackgroundTimeClient {
        get { self[BackgroundTimeClient.self] }
        set { self[BackgroundTimeClient.self] = newValue }
    }
}

@MainActor
private final class BackgroundTask {
    private var id = UIBackgroundTaskIdentifier.invalid

    static func begin() -> BackgroundTask {
        let task = BackgroundTask()
        task.id = UIApplication.shared.beginBackgroundTask(withName: "Release machine") {
            // iOS terminates an app that does not end its task when the time runs out.
            task.end()
        }
        return task
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
