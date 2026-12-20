// 啟動畫面的 UI 測試：在每種外觀設定下啟動 app 並截圖。目前是 Xcode 產生的範本。

import XCTest

final class VendingMachineUITestsLaunchTests: XCTestCase {

    /// 在每種 UI 設定（例如淺色、深色模式）下各跑一次。
    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 啟動 app 並把啟動畫面的截圖附在測試結果裡。
    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        // 可以在這裡加入啟動後、截圖前的步驟，例如登入測試帳戶或切到某個畫面。
        // XCUIAutomation 文件：
        // https://developer.apple.com/documentation/xcuiautomation

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
