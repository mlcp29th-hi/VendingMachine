// 向 iOS 要求背景執行時間，讓 app 進入背景後還能完成購買、再斷線釋放販賣機。

import ComposableArchitecture
import UIKit

/// 使用者離開 app 後，讓 app 再執行一小段時間。
@DependencyClient
struct BackgroundTimeClient: Sendable {
    /// 執行 operation，並要求 iOS 在它結束前不要暫停 app。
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

/// 包裝 UIKit 的背景任務，確保只結束一次。
@MainActor
private final class BackgroundTask {
    private var id = UIBackgroundTaskIdentifier.invalid

    /// 開始一個背景任務。
    static func begin() -> BackgroundTask {
        let task = BackgroundTask()
        task.id = UIApplication.shared.beginBackgroundTask(withName: "Release machine") {
            // 時間用完時一定要結束任務，否則 iOS 會強制終止 app。
            task.end()
        }
        return task
    }

    /// 結束背景任務，重複呼叫也沒關係。
    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
