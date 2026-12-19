# VendingMachine

[販賣機韌體](https://github.com/Coen-Wu/vending-machine)的 iOS 附加 app：用藍牙連上販賣機，註冊或登入帳戶，再用帳戶餘額購買商品。販賣機本身不需要手機也能投幣購買，這個 app 是額外的操作方式。

- 用藍牙找到附近的販賣機並連線
- 註冊、登入帳戶，隨時看到最新餘額
- 用帳戶餘額購買商品，出貨失敗時顯示退款
- 走近販賣機時，手機收到通知，點一下就自動連線

app 以 SwiftUI 和 [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture)（TCA）撰寫，用 Swift Testing 寫單元測試。

## 目錄

- [使用方式](#使用方式)
  - [連線、登入與購買](#連線登入與購買)
  - [走近通知](#走近通知)
  - [自動釋放販賣機](#自動釋放販賣機)
- [軟體架構](#軟體架構)
  - [專案結構](#專案結構)
  - [畫面流程](#畫面流程)
  - [模組](#模組)
  - [藍牙通訊](#藍牙通訊)
  - [iBeacon 偵測](#ibeacon-偵測)
- [開發方法與驗證](#開發方法與驗證)
  - [先寫規格：OpenSpec（SDD）](#先寫規格openspecsdd)
  - [先寫測試：單元測試（TDD）](#先寫測試單元測試tdd)
  - [模擬販賣機](#模擬販賣機)
- [編譯與執行](#編譯與執行)
- [可調整參數](#可調整參數)

## 使用方式

### 連線、登入與購買

1. 打開 app，畫面會列出附近的販賣機，點一台連線。藍牙沒開、沒有權限或裝置不支援時，畫面會說明原因。
2. 輸入名稱和 PIN，按登入；沒有帳戶就按註冊。名稱是 1~8 個英文字母或數字，不分大小寫；PIN 是 4 個數字。格式不對時按鈕不能按。
3. 進入商品畫面，看到餘額和 4 個商品，餘額夠的商品才能按。點一下就扣款出貨。

| 商品 | 價格 |
|---|---|
| 1、2 | $20 |
| 3、4 | $10 |

- 帳戶只能在販賣機投幣加值，app 沒有儲值功能。餘額是 $0 時，畫面會提醒到販賣機投幣。
- 登入後每 2 秒向販賣機查一次餘額，所以在販賣機投幣後，app 上的餘額很快就會更新。
- 出貨訊息顯示 4 秒，這段時間不能再買。
- 販賣機忙碌時會請你稍後再試；商品賣完而無法出貨時，錢會退回帳戶，app 會顯示退款。
- 購買時連線中斷的話，app 不知道有沒有扣款，所以不會自動重試，而是提醒你重新登入後確認餘額。

### 走近通知

販賣機的 HM-10 藍牙模組同時廣播 iBeacon。從連線畫面進入通知設定並打開後，手機偵測到販賣機時會發出「附近有販賣機，點一下連線」的通知，即使 app 沒有開著也一樣。

- 預設關閉。打開時 app 才會要求通知權限和位置權限；位置權限要選「永遠」，才能在 app 關閉時偵測。權限不足時設定畫面會說明要去哪裡打開。
- 點通知後 app 會自動找名稱為 `VM-07` 的販賣機並連線。10 秒內沒找到，會說明它可能正被別人使用。
- 為了避免一直跳通知，通知後、或自己連線過販賣機後，一段時間內不再通知。間隔可以設成 30 分鐘（預設）、1 分鐘或不限制。
- app 開在畫面上時不會通知。

### 自動釋放販賣機

販賣機一次只能連一支手機，所以 app 不用時會主動斷線，讓其他人可以使用：

- 登入畫面 30 秒沒有操作。
- app 進入背景 5 秒；如果正在購買，會等出貨完成才斷線。

斷線後回到連線畫面，並說明斷線的原因。清單上找不到販賣機時，畫面也會提示它可能正被別人使用。

## 軟體架構

### 專案結構

| 路徑 | 內容 |
|---|---|
| `VendingMachine/` | app target，只放圖示等資源，程式都在 `Features` |
| `Features/` | Swift Package，包含所有畫面、邏輯和單元測試 |
| `Features/Sources/Features/` | 依功能分資料夾：`App`、`Connect`、`Login`、`Shop`、`NearbyAlerts`、`Dependencies` |
| `Features/Tests/FeaturesTests/` | 單元測試 |
| `VendingMachineUITests/` | UI 測試 |
| `openspec/` | 每個功能的提案、規格、設計和工作清單（見「開發方法與驗證」） |
| `AGENTS.md` | 開發規範 |

### 畫面流程

app 一次只顯示一個畫面，對應販賣機的狀態：

```mermaid
stateDiagram-v2
    state "連線畫面 Connect" as Connect
    state "登入畫面 Login" as Login
    state "商品畫面 Shop" as Shop

    [*] --> Connect
    Connect --> Login : 連線成功
    Login --> Shop : 登入／註冊成功
    Login --> Connect : 中斷連線／30 秒沒操作
    Shop --> Connect : 登出
    Shop --> Login : 販賣機已將你登出
    Login --> Connect : 連線中斷／背景 5 秒
    Shop --> Connect : 連線中斷／背景 5 秒
```

- 販賣機 2 分鐘沒操作會自動登出。app 查餘額被拒時就知道已被登出，回到登入畫面。
- 點走近通知會從連線畫面開始自動連線；已經在登入或商品畫面時，點舊的通知不會有影響。

### 模組

每個畫面是一個 TCA reducer，邏輯和畫面分開，邏輯可以不開 app 直接測試。跟硬體有關的部分都包成 dependency，測試時換成假的。

| 檔案 | 負責 |
|---|---|
| `App/AppFeature.swift` | 切換畫面、處理連線中斷、背景斷線、走近通知 |
| `Connect/ConnectFeature.swift` | 掃描販賣機、連線、顯示藍牙問題和斷線原因、走近通知開關 |
| `Login/LoginFeature.swift` | 登入、註冊、30 秒沒操作就斷線 |
| `Login/Credentials.swift` | 名稱和 PIN 的格式檢查 |
| `Shop/ShopFeature.swift` | 顯示餘額、定時查詢、購買、退款、登出 |
| `Shop/Item.swift` | 商品和價格 |
| `NearbyAlerts/` | 走近通知的設定畫面，以及決定要不要通知的規則 |
| `Dependencies/MachineClient/` | 藍牙連線和販賣機指令，另有模擬販賣機 |
| `Dependencies/BeaconClient/` | 用 Core Location 偵測 iBeacon |
| `Dependencies/NotificationClient/` | 發出本機通知、接收點擊 |
| `Dependencies/BackgroundTimeClient.swift` | 進入背景後向 iOS 要求額外時間，讓購買能完成 |

### 藍牙通訊

app 用 Core Bluetooth 連 HM-10 模組的 `FFE0` 服務、`FFE1` 特徵，傳送純文字指令，每行以換行結尾。指令與韌體的[手機藍牙指令](https://github.com/Coen-Wu/vending-machine#手機藍牙指令)相同：

| 指令 | 用途 |
|---|---|
| `REG,名稱,PIN` | 註冊並登入 |
| `LOGIN,名稱,PIN` | 登入 |
| `BAL` | 查詢餘額 |
| `BUY,商品` | 購買 |
| `LOGOUT` | 登出 |

- 藍牙封包不一定剛好是一行，`LineBuffer` 先把收到的資料拼成完整的一行再解析。HM-10 自己送出的 `AT+...` 訊息和看不懂的行會被忽略。
- 販賣機的回覆不會說是回答哪個指令，所以 `MachineLink` 一次只送一個指令，收到回覆才送下一個。
- 2 秒內沒收到回覆就斷線，否則晚到的回覆會被當成下一個指令的回答。
- `REFUND,BAL=餘額` 是販賣機主動送的通知，不算任何指令的回覆，會另外交給商品畫面處理。

### iBeacon 偵測

iOS 不會說 iBeacon 屬於哪個藍牙裝置，所以 app 用固定的設定把兩者對應起來，寫在 `MachineBeacon.swift`：

| 項目 | 設定值 |
|---|---|
| UUID | `3C9E53E4-B939-4C38-B038-76107808290A` |
| major、minor | 1、7 |
| 藍牙名稱 | `VM-07` |

這些值要和販賣機 HM-10 模組裡的設定一致，設定方式見韌體 README 的「設定 HM-10 的 iBeacon」。偵測使用 `CLMonitor`，iOS 會在偵測到 iBeacon 時於背景喚醒 app。

## 開發方法與驗證

這個專案結合規格驅動開發（Spec-Driven Development，SDD）和測試驅動開發（Test-Driven Development，TDD）：先用 OpenSpec 寫出規格，規格裡的每個情境再先寫成測試，最後才寫程式。細節見 [AGENTS.md](AGENTS.md)。

### 先寫規格：OpenSpec（SDD）

新功能在寫程式之前，先在 `openspec/changes/` 寫一份變更：提案、規格（用情境描述 app 該有的行為）、設計和工作清單，確認後才實作。完成後規格合併到 `openspec/specs/`，變更移到 `openspec/changes/archive/`。

目前有 4 份規格：

| 規格 | 內容 |
|---|---|
| `machine-connection` | 掃描、連線、斷線、指令的收發、自動釋放販賣機 |
| `machine-account` | 註冊、登入、登出、餘額更新 |
| `machine-purchase` | 商品、購買、退款、購買失敗的說明 |
| `nearby-alerts` | 走近通知與其設定 |

### 先寫測試：單元測試（TDD）

`Features/Tests/FeaturesTests/` 用 Swift Testing 寫了 129 個測試，reducer 用 TCA 的 `TestStore` 測試。藍牙、時鐘、通知、iBeacon 都換成假的，所以測試不需要販賣機和實體手機，也不用真的等待：例如「30 秒沒操作就斷線」是讓測試時鐘前進 30 秒來驗證。

規格裡的每個情境都有對應的測試。每個行為都照下面三步驟開發：

1. **Red**：先寫一個新行為的測試，執行並確認它因為結果不符而失敗。編譯錯誤不算，缺少的型別或函式要先補一個最小的空殼。
2. **Green**：只寫剛好能讓測試通過的程式，再跑全部單元測試。
3. **Refactor**：在不改變行為的前提下整理程式，全部單元測試仍要通過。

修 bug 時也一樣，先寫一個能重現 bug 的測試。不能為了通過而放寬、跳過或刪除測試。測試和讓它通過的程式放在同一個 commit，所以每個 commit 都能通過全部測試。

`Features` 只支援 iOS，所以要在 iOS 模擬器上跑測試：

```bash
R="$(mktemp -d)/unit.xcresult"
cd Features && xcodebuild test -scheme Features \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -skipMacroValidation -resultBundlePath "$R" -quiet
xcrun xcresulttool get test-results summary --path "$R"
```

`xcodebuild` 不會印出失敗原因，要看結果摘要裡的 `failureText`。

### 模擬販賣機

iOS 模擬器沒有藍牙，所以在模擬器上執行時，app 會自動改連一台存在記憶體裡的模擬販賣機（`MachineClient+Simulated.swift`），SwiftUI 預覽也是用它：

- 清單上只有一台「Simulated machine」。
- 新帳戶一開始有 $50，因為模擬器無法投幣。
- 商品 4 永遠賣完，用來看退款畫面。

實體手機則連真正的販賣機。

## 編譯與執行

需要 Xcode 26 以上，app 支援 iOS 26.5 以上。

1. 用 Xcode 開啟 `VendingMachine.xcodeproj`，第一次開啟會自動下載 TCA。
2. 選 `VendingMachine` scheme。
3. 要連真正的販賣機，請選實體 iPhone 並在 Signing & Capabilities 設定自己的 Team；只想看畫面，選模擬器即可（會連模擬販賣機）。
4. 按 Run。

第一次開啟時 iOS 會要求藍牙權限。

## 可調整參數

| 參數 | 位置 | 目前值 |
|---|---|---|
| 商品價格 | `Shop/Item.swift` | $20、$20、$10、$10 |
| 名稱與 PIN 格式 | `Login/Credentials.swift` | 1~8 個英數字、4 位數字 |
| 查詢餘額的間隔、出貨訊息顯示時間 | `Shop/ShopFeature.swift` | 2 秒、4 秒 |
| 等待回覆的時間 | `Dependencies/MachineClient/MachineLink.swift` | 2 秒 |
| 連線逾時、點通知後尋找販賣機的時間 | `Connect/ConnectFeature.swift` | 10 秒、10 秒 |
| 登入畫面沒操作就斷線的時間 | `Login/LoginFeature.swift` | 30 秒 |
| 進入背景多久後斷線 | `App/AppFeature.swift` | 5 秒 |
| iBeacon 的 UUID、major、minor 和販賣機名稱 | `Dependencies/BeaconClient/MachineBeacon.swift` | 見「iBeacon 偵測」 |

商品價格要和韌體 `account.h` 的 `PRICE_ITEM1`~`4` 一致；iBeacon 設定要和 HM-10 模組一致。
