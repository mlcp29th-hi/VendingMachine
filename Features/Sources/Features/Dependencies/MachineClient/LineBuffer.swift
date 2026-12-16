import Foundation

/// Joins Bluetooth packets into lines, since a packet can hold part of a line or several lines.
struct LineBuffer {
    private var pending: [UInt8] = []

    /// Adds a packet and returns the lines it completes, without their line endings.
    mutating func append(_ packet: Data) -> [String] {
        var lines: [String] = []
        // Works on bytes because Swift treats "\r\n" as a single `Character`.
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
