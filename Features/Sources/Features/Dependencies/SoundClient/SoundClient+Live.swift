import AudioToolbox
import Foundation

extension SoundClient {
    /// System sounds follow silent mode, and play over music without stopping it.
    static func live() -> Self {
        let coin = systemSound(named: "coin")
        return Self(playCoin: {
            if let coin { AudioServicesPlaySystemSound(coin) }
        })
    }

    /// Nil if the file cannot be loaded, because a missing sound must not stop anyone from buying.
    private static func systemSound(named name: String) -> SystemSoundID? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "wav") else { return nil }
        var id = SystemSoundID()
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError
        else { return nil }
        return id
    }
}
