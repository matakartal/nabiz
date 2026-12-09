// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CryptoKit
import Foundation

/// Two-factor codes (TOTP, RFC 6238) from a site's setup key or its `otpauth://` link, worked out on this Mac.
/// Nothing is kept: the key is used for the code and forgotten.
struct TOTP: Equatable {
    enum Algorithm: String { case sha1 = "SHA1", sha256 = "SHA256", sha512 = "SHA512" }

    let secret: Data
    var digits = 6
    var period = 30
    var algorithm = Algorithm.sha1
    var issuer: String?
    var account: String?

    /// "JBSW Y3DP EHPK 3PXP" (the key a site shows) or an `otpauth://totp/…` link (what its QR code holds).
    static func parse(_ text: String) -> TOTP? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("otpauth://") { return link(text) }
        guard let secret = base32(text), secret.count >= 10 else { return nil }
        return TOTP(secret: secret)
    }

    private static func link(_ text: String) -> TOTP? {
        guard let parts = URLComponents(string: text), parts.host?.lowercased() == "totp" else { return nil }
        let items = parts.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name.lowercased() == name }?.value }
        guard let secret = value("secret").flatMap(base32), !secret.isEmpty else { return nil }
        var code = TOTP(secret: secret)
        if let digits = value("digits").flatMap(Int.init), (6...8).contains(digits) { code.digits = digits }
        if let period = value("period").flatMap(Int.init), (10...300).contains(period) { code.period = period }
        if let name = value("algorithm"), let algorithm = Algorithm(rawValue: name.uppercased()) { code.algorithm = algorithm }
        // The label is "Issuer:account" or just "account".
        let label = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let pieces = label.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        code.issuer = value("issuer") ?? (pieces.count == 2 ? pieces[0] : nil)
        code.account = pieces.last.flatMap { $0.isEmpty ? nil : $0 }
        return code
    }

    /// Base32 (RFC 4648), as sites show keys: any case, spaces, line breaks and dashes allowed, padding optional. nil for
    /// anything else, so ordinary words aren't taken for a key.
    static func base32(_ text: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        let cleaned = text.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
        guard !cleaned.isEmpty else { return nil }
        var bits = 0, value = 0
        var bytes: [UInt8] = []
        for character in cleaned {
            guard let index = alphabet.firstIndex(of: character) else { return nil }
            value = (value << 5) | index
            bits += 5
            if bits >= 8 {
                bytes.append(UInt8((value >> (bits - 8)) & 0xFF))
                bits -= 8
            }
        }
        return Data(bytes)
    }

    /// The code for this moment ("492039").
    func code(at date: Date = Date()) -> String {
        var counter = UInt64(max(0, date.timeIntervalSince1970) / Double(period)).bigEndian
        let message = Data(bytes: &counter, count: 8)
        let key = SymmetricKey(data: secret)
        let hash: [UInt8] = switch algorithm {
        case .sha1: Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        let offset = Int(hash[hash.count - 1] & 0x0F)
        let number = (UInt32(hash[offset] & 0x7F) << 24) | (UInt32(hash[offset + 1]) << 16) | (UInt32(hash[offset + 2]) << 8) | UInt32(hash[offset + 3])
        var modulo: UInt32 = 1
        for _ in 0..<digits { modulo *= 10 }
        let text = String(number % modulo)
        return String(repeating: "0", count: digits - text.count) + text
    }

    /// Seconds until the code changes.
    func secondsLeft(at date: Date = Date()) -> Int {
        period - Int(date.timeIntervalSince1970) % period
    }

    /// "492 039", easier to read off.
    static func spaced(_ code: String) -> String {
        let middle = code.count / 2
        return String(code.prefix(middle)) + " " + String(code.dropFirst(middle))
    }
}
