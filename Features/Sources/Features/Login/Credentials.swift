// 檢查帳戶名稱和 PIN 的格式，規則和販賣機韌體相同。
// 格式不對時登入、註冊按鈕不能按，不必送到販賣機才被拒絕。

/// 販賣機對名稱和 PIN 的限制。
enum Credentials {
    /// 名稱是否為 1~8 個英文字母或數字。
    static func isValidName(_ name: String) -> Bool {
        let scalars = name.unicodeScalars
        return (1...8).contains(scalars.count) && scalars.allSatisfy {
            // 用字碼範圍判斷，因為 `Character.isNumber` 也接受全形數字等其他文字。
            (0x30...0x39).contains($0.value)
                || (0x41...0x5A).contains($0.value)
                || (0x61...0x7A).contains($0.value)
        }
    }

    /// PIN 是否剛好是 4 個 0~9 的數字。
    static func isValidPIN(_ pin: String) -> Bool {
        let scalars = pin.unicodeScalars
        return scalars.count == 4 && scalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }
}
