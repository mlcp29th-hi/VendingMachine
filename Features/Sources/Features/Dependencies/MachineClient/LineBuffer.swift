// 把藍牙封包拼成完整的一行。販賣機的回覆以換行結尾，但封包的切法不固定。

import Foundation

/// 把藍牙封包組成一行一行，因為一個封包可能只有半行，也可能有好幾行。
struct LineBuffer {
    private var pending: [UInt8] = []

    /// 加入一個封包，回傳因此完成的行，不含行尾的換行。
    mutating func append(_ packet: Data) -> [String] {
        var lines: [String] = []
        // 以位元組處理，因為 Swift 把 "\r\n" 當成一個 `Character`。
        for byte in packet {
            switch byte {
            case UInt8(ascii: "\n"):
                lines.append(String(decoding: pending, as: UTF8.self))
                pending.removeAll()
            case UInt8(ascii: "\r"):
                break
            default:
                pending.append(byte)
            }
        }
        return lines
    }
}
