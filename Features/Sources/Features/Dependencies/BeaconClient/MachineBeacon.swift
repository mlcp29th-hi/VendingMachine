import Foundation

/// What a machine's Bluetooth module broadcasts.
///
/// iOS does not say which Bluetooth device a beacon belongs to, so the name links the two.
struct MachineBeacon: Equatable, Sendable {
    var uuid: UUID
    var major: UInt16
    var minor: UInt16
    /// The name the same module shows when the app scans for machines.
    var machineName: String

    /// Must match the settings stored in the machine's HM-10 module.
    static let vm07 = Self(
        uuid: UUID(uuidString: "3C9E53E4-B939-4C38-B038-76107808290A")!,
        major: 1,
        minor: 7,
        machineName: "VM-07"
    )
}
