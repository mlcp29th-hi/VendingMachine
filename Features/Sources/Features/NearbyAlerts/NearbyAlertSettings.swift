import ComposableArchitecture
import Foundation

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether the user wants to be told about a nearby machine.
    static var alertsAreOn: Self { Self[.appStorage("alertsAreOn"), default: false] }
}

extension SharedKey where Self == AppStorageKey<RepeatLimit>.Default {
    static var alertRepeatLimit: Self {
        Self[.appStorage("alertRepeatLimit"), default: .thirtyMinutes]
    }
}

extension SharedKey where Self == AppStorageKey<Date?>.Default {
    /// When an alert was last shown, or a connection last started or ended.
    static var alertsQuietSince: Self { Self[.appStorage("alertsQuietSince"), default: nil] }
}
