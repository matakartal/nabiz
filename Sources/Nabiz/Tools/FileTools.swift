// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// What the PDF and picture tools share: which files they got, where a result goes and what it is called, and the page
/// numbers and sizes typed for them. Pure functions, tested.
enum FileTools {
    /// The files handed over, sorted the way Finder shows them ("2.pdf" before "10.pdf").
    struct Selection: Equatable {
        let pdfs: [URL]
        let images: [URL]
        let videos: [URL]
        /// Every file, of any kind: each one can at least be checked (SHA-256).
        let all: [URL]

        init(_ urls: [URL]) {
            var seen = Set<String>()
            let files = urls.filter { url in
                var folder: ObjCBool = false
                return seen.insert(url.path).inserted && FileManager.default.fileExists(atPath: url.path, isDirectory: &folder) && !folder.boolValue
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            pdfs = files.filter { $0.pathExtension.lowercased() == "pdf" }
            images = files.filter(ImageTools.isImage)
            videos = files.filter(VideoTools.isVideo)
            all = files
        }

        var isEmpty: Bool { all.isEmpty }

        /// "rapor.pdf", or "3 files".
        var title: String {
            all.count == 1 ? all[0].lastPathComponent : L("\(all.count) dosya", "\(all.count) files")
        }
    }

    static func size(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func bytes(_ count: Int64) -> String { ByteCountFormatter.string(fromByteCount: count, countStyle: .file) }

    /// "−62% · 4,1 MB → 1,6 MB".
    static func saving(before: Int64, after: Int64) -> String {
        let percent = before > 0 ? Int((Double(before - after) / Double(before) * 100).rounded()) : 0
        return "−\(percent)% · \(bytes(before)) → \(bytes(after))"
    }

    /// Next to the original; in Downloads when its folder can't be written to (a disk image, someone else's folder).
    static func folder(for url: URL) -> URL {
        let folder = url.deletingLastPathComponent()
        if FileManager.default.isWritableFile(atPath: folder.path) { return folder }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? folder
    }

    /// "name.ext", or "name 2.ext" when that is taken, so nothing is ever written over.
    static func unique(_ name: String, _ ext: String?, in folder: URL) -> URL {
        func candidate(_ number: Int) -> URL {
            let base = number == 1 ? name : "\(name) \(number)"
            return folder.appendingPathComponent(ext.map { "\(base).\($0)" } ?? base)
        }
        var number = 1
        while FileManager.default.fileExists(atPath: candidate(number).path) { number += 1 }
        return candidate(number)
    }

    /// A new file next to `source`, named after it with a note: "report (smaller).pdf". A "/" typed in the note (a
    /// watermark's words) would make it a folder, so it becomes "-".
    static func output(for source: URL, note: String?, ext: String? = nil) -> URL {
        let name = source.deletingPathExtension().lastPathComponent
        let note = note?.replacingOccurrences(of: "/", with: "-")
        return unique(note.map { "\(name) (\($0))" } ?? name, ext ?? source.pathExtension, in: folder(for: source))
    }

    /// "1-3, 5", "2-" (to the end), "-3" (from the start), "son"/"last" → 0-based page indexes, in the order typed,
    /// each once. nil when it isn't page numbers or a page doesn't exist.
    static func pages(_ text: String, count: Int) -> [Int]? {
        // "2 - 4" is one range, not "2", "-" (every page) and "4".
        let text = text.lowercased().replacingOccurrences(of: "–", with: "-").replacing(/\s*-\s*/, with: "-")
        guard count > 0, text.contains(where: \.isNumber) || text.contains("son") || text.contains("last") else { return nil }
        var result: [Int] = []
        for part in text.split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" }) {
            let piece = String(part).replacingOccurrences(of: "son", with: "\(count)").replacingOccurrences(of: "last", with: "\(count)")
            let bounds = piece.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            let range: ClosedRange<Int>
            switch bounds.count {
            case 1:
                guard let page = Int(bounds[0]) else { return nil }
                range = page...page
            case 2:
                let start = bounds[0].isEmpty ? 1 : Int(bounds[0])
                let end = bounds[1].isEmpty ? count : Int(bounds[1])
                guard let start, let end, start <= end else { return nil }
                range = start...end
            default:
                return nil
            }
            guard range.lowerBound >= 1, range.upperBound <= count else { return nil }
            for page in range where !result.contains(page - 1) { result.append(page - 1) }
        }
        return result.isEmpty ? nil : result
    }

    /// 0-based indexes back to "1-3, 5" for names and messages.
    static func pageLabel(_ pages: [Int]) -> String {
        var parts: [String] = []
        var index = 0
        while index < pages.count {
            var end = index
            while end + 1 < pages.count, pages[end + 1] == pages[end] + 1 { end += 1 }
            parts.append(end > index ? "\(pages[index] + 1)-\(pages[end] + 1)" : "\(pages[index] + 1)")
            index = end + 1
        }
        return parts.joined(separator: ", ")
    }
}
