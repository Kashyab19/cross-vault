import Foundation

extension Data {
    /// Encode bytes as Crockford Base32 in dash-separated groups of 4, e.g.
    /// `K7Q2-9F3M-...`. Easy to read aloud / write down. Display-only.
    func base32CrockfordGrouped(groupSize: Int = 4) -> String {
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        var bits = 0, value = 0
        var output = ""
        for byte in self {
            value = (value << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                output.append(alphabet[(value >> bits) & 0x1F])
            }
        }
        if bits > 0 {
            output.append(alphabet[(value << (5 - bits)) & 0x1F])
        }
        let groups = stride(from: 0, to: output.count, by: groupSize).map { start -> String in
            let s = output.index(output.startIndex, offsetBy: start)
            let e = output.index(s, offsetBy: groupSize, limitedBy: output.endIndex) ?? output.endIndex
            return String(output[s..<e])
        }
        return groups.joined(separator: "-")
    }
}
