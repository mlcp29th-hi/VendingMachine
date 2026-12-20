// app target 只負責打包；畫面、邏輯和 @main 進入點都在 Features 套件裡，
// 匯入它就能讓 app 執行 Features 裡的 VendingMachineApp。

import Features
