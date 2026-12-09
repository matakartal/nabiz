// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CryptoKit
import Foundation

/// A file's fingerprint (SHA-256 and the older kinds), read in pieces so a large download doesn't fill the memory,
/// and the check against one a website gives.
enum FileHash {
    /// MD5, SHA-1, SHA-256 or SHA-512 of the file, as lowercase hex.
    static func of(_ url: URL, _ kind: DevUtils.HashKind) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var md5 = Insecure.MD5(), sha1 = Insecure.SHA1(), sha256 = SHA256(), sha512 = SHA512()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            switch kind {
            case .md5: md5.update(data: chunk)
            case .sha1: sha1.update(data: chunk)
            case .sha256: sha256.update(data: chunk)
            case .sha512: sha512.update(data: chunk)
            }
        }
        let bytes: [UInt8] = switch kind {
        case .md5: Array(md5.finalize())
        case .sha1: Array(sha1.finalize())
        case .sha256: Array(sha256.finalize())
        case .sha512: Array(sha512.finalize())
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// A hash pasted from a website: 32, 40, 64 or 128 hex digits, maybe with spaces, a "sha256:" label, a file
    /// name after it (as `shasum` prints) or before it ("SHA256 (file.zip) = …", as `openssl` and BSD tools print).
    /// Gives the kind its length means and the digits in lowercase.
    static func expected(_ text: String) -> (kind: DevUtils.HashKind, hex: String)? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for label in ["sha256:", "sha-256:", "sha512:", "sha-512:", "sha1:", "sha-1:", "md5:"] where text.hasPrefix(label) {
            text = String(text.dropFirst(label.count)).trimmingCharacters(in: .whitespaces)
        }
        let lengths = [32, 40, 64, 128]
        // "e3b0…855  file.zip" or "SHA256 (file.zip) = e3b0…855": the word that is a whole hash; else the digits
        // written in groups.
        let words = text.split(whereSeparator: { $0.isWhitespace || "*()=".contains($0) }).map(String.init)
        let whole = words.first { $0.allSatisfy(\.isHexDigit) && lengths.contains($0.count) }
        let hex = whole ?? text.filter { !$0.isWhitespace }
        guard hex.allSatisfy(\.isHexDigit) else { return nil }
        let kind: DevUtils.HashKind? = switch hex.count {
        case 32: .md5
        case 40: .sha1
        case 64: .sha256
        case 128: .sha512
        default: nil
        }
        return kind.map { ($0, hex) }
    }

    /// "sha256sum" lines for several files: "hash  name".
    static func listing(_ files: [(name: String, hash: String)]) -> String {
        files.map { "\($0.hash)  \($0.name)" }.joined(separator: "\n")
    }
}
