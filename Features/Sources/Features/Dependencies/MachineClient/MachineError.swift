enum MachineError: Error, Equatable {
    case refused
    case nameTaken
    case full
    case busy
    case connectionFailed
    case disconnected
}
