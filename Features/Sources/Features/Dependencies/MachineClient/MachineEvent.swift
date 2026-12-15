/// Something the machine or the connection reports without being asked.
enum MachineEvent: Equatable {
    case refunded(balance: Int)
    case disconnected
}
