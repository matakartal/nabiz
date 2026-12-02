// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// Chat search: every word has to turn up in the title, the folder's name or a message (no accents, ı = i). Chats
/// whose title holds the words come first, then the newest; each hit carries the best few words around a match.
@MainActor
enum AIChatSearch {
    struct Hit {
        let chat: AIConversation
        let snippet: String?
        /// How many messages matched.
        let count: Int
        let inFolder: String?
    }

    static func words(_ query: String) -> [String] { SettingsIndex.words(query) }

    /// Each message's text as searched, kept from one letter typed to the next: folding a long history again on
    /// every key made typing in the search lag.
    private static var folded: [UUID: (text: String, folded: String)] = [:]

    static func run(_ query: String, in chats: [AIConversation], folders: [AIFolder]) -> [Hit] {
        let words = words(query)
        guard !words.isEmpty else { return [] }
        var scored: [(hit: Hit, score: Int)] = []
        // Only the messages searched now are kept, so deleted chats don't stay in memory.
        var kept: [UUID: (text: String, folded: String)] = [:]
        defer { folded = kept }
        for chat in chats {
            let title = SettingsIndex.fold(chat.title)
            let folderName = chat.folder.flatMap { id in folders.first { $0.id == id }?.name }
            let folder = folderName.map(SettingsIndex.fold) ?? ""
            let texts = chat.messages.map { message in
                if let cached = folded[message.id], cached.text == message.text {
                    kept[message.id] = cached
                    return cached.folded
                }
                let text = SettingsIndex.fold(message.text)
                kept[message.id] = (message.text, text)
                return text
            }
            guard words.allSatisfy({ word in title.contains(word) || folder.contains(word) || texts.contains { $0.contains(word) } })
            else { continue }
            func found(_ text: String) -> Int { words.filter { text.contains($0) }.count }
            let matched = texts.indices.filter { found(texts[$0]) > 0 }
            // The newest message holding the most of the words.
            let best = matched.max { found(texts[$0]) == found(texts[$1]) ? $0 < $1 : found(texts[$0]) < found(texts[$1]) }
            var score = found(title) * 100 + (title.hasPrefix(words[0]) ? 50 : 0) + (folder.isEmpty ? 0 : found(folder) * 40)
            if chat.archived { score -= 10 }
            let hit = Hit(chat: chat, snippet: best.map { snippet(chat.messages[$0].text, texts[$0], words) },
                          count: matched.count, inFolder: found(folder) > 0 ? folderName : nil)
            scored.append((hit, score))
        }
        return scored.sorted { $0.score == $1.score ? $0.hit.chat.updated > $1.hit.chat.updated : $0.score > $1.score }.map(\.hit)
    }

    /// A few words before the first match and more after it, on one line.
    static func snippet(_ text: String, _ folded: String, _ words: [String]) -> String {
        let original = Array(text)
        var at = 0
        if folded.count == original.count,
           let range = words.compactMap({ folded.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }) {
            at = folded.distance(from: folded.startIndex, to: range.lowerBound)
        }
        let start = max(0, at - 30), end = min(original.count, at + 90)
        let piece = String(original[start..<end]).replacingOccurrences(of: "\n", with: " ")
        return (start > 0 ? "…" : "") + piece + (end < original.count ? "…" : "")
    }

    /// Every place the words turn up, set in the strong font and full colour.
    static func highlighted(_ text: String, _ words: [String], strong: Font) -> AttributedString {
        var result = AttributedString(text)
        let folded = SettingsIndex.fold(text)
        guard !words.isEmpty, folded.count == text.count else { return result }
        for word in words where !word.isEmpty {
            var from = folded.startIndex
            while let range = folded.range(of: word, range: from..<folded.endIndex) {
                let offset = folded.distance(from: folded.startIndex, to: range.lowerBound)
                let length = folded.distance(from: range.lowerBound, to: range.upperBound)
                let lower = result.index(result.startIndex, offsetByCharacters: offset)
                let upper = result.index(lower, offsetByCharacters: length)
                result[lower..<upper].font = strong
                result[lower..<upper].foregroundColor = Theme.text
                from = range.upperBound
            }
        }
        return result
    }

    /// "3 messages · Work · Archived · 2 days ago"
    static func detail(_ hit: Hit) -> String {
        var parts: [String] = []
        if hit.count > 0 { parts.append(L("\(hit.count) mesaj", hit.count == 1 ? "1 message" : "\(hit.count) messages")) }
        if let folder = hit.inFolder { parts.append(folder) }
        if hit.chat.archived { parts.append(L("Arşivde", "Archived")) }
        parts.append(hit.chat.updated.formatted(.relative(presentation: .named).locale(Format.locale)))
        return parts.joined(separator: " · ")
    }
}
