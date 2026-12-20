// UI 測試：啟動 app 並量測啟動時間。目前是 Xcode 產生的範本。

import XCTest

final class VendingMachineUITests: XCTestCase {

    /// 每個測試開始前執行。
    override func setUpWithError() throws {
        // 每個測試方法執行前都會呼叫這裡，可以放共用的設定。

        // UI 測試通常一失敗就停止比較好。
        continueAfterFailure = false

        // UI 測試執行前要先設好初始狀態（例如螢幕方向），setUp 是適合的地方。
    }

    /// 每個測試結束後執行。
    override func tearDownWithError() throws {
        // 每個測試方法結束後都會呼叫這裡，可以放清理的程式。
    }

    /// 啟動 app 的範例測試。
    @MainActor
    func testExample() throws {
        // UI 測試必須先啟動要測試的 app。
        let app = XCUIApplication()
        app.launch()

        // 用 XCTAssert 等函式檢查結果是否正確。
        // XCUIAutomation 文件：
        // https://developer.apple.com/documentation/xcuiautomation
    }

    /// 量測 app 啟動要多久。
    @MainActor
    func testLaunchPerformance() throws {
        // 量測 app 啟動所需的時間。
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
