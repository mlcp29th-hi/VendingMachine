/// The limits the machine puts on names and PINs.
enum Credentials {
    /// 1 to 8 English letters or digits.
    static func isValidName(_ name: String) -> Bool {
        let scalars = name.unicodeScalars
        return (1...8).contains(scalars.count) && scalars.allSatisfy {
            // Written as code points, because `Character.isNumber` accepts other scripts.
            (0x30...0x39).contains($0.value)
                || (0x41...0x5A).contains($0.value)
                || (0x61...0x7A).contains($0.value)
        }
    }

    /// Exactly 4 digits from 0 to 9.
    static func isValidPIN(_ pin: String) -> Bool {
        let scalars = pin.unicodeScalars
        return scalars.count == 4 && scalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }
}
