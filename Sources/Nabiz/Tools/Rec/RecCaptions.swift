// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AVFoundation
import Speech

/// Captions from what was said, recognised on this Mac only (a Mac that can't do it on device says so instead of
/// sending the sound to Apple):
/// the microphone if there is one, else the Mac's sound; split into short lines at pauses and sentence ends.
enum RecCaptions {
    enum Failure: Error { case noAudio, notAllowed, unavailable, notOnDevice }

    static func transcribe(_ meta: RecMeta, locale: Locale) async throws -> [RecCaption] {
        guard await allowed() else { throw Failure.notAllowed }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else { throw Failure.unavailable }
        // The editor promises the sound never leaves the Mac, so a recogniser that would need Apple's servers isn't used.
        guard recognizer.supportsOnDeviceRecognition else { throw Failure.notOnDevice }
        let audio = try await extractAudio(meta)
        defer { try? FileManager.default.removeItem(at: audio) }
        let request = SFSpeechURLRecognitionRequest(url: audio)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = true
        let segments: [(String, Double, Double)] = try await withCheckedThrowingContinuation { continuation in
            var finished = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !finished else { return }
                if let result, result.isFinal {
                    finished = true
                    continuation.resume(returning: result.bestTranscription.segments.map { ($0.substring, $0.timestamp, $0.duration) })
                } else if let error {
                    finished = true
                    continuation.resume(throwing: error)
                }
            }
        }
        return lines(segments)
    }

    private static func allowed() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    /// The voice track alone, as an m4a in the caches folder.
    private static func extractAudio(_ meta: RecMeta) async throws -> URL {
        let source = AVURLAsset(url: RecStore.video(for: meta.id))
        let tracks = try await source.loadTracks(withMediaType: .audio)
        // The microphone is written after the Mac's sound.
        guard let voice = tracks.last else { throw Failure.noAudio }
        let duration = try await source.load(.duration)
        let composition = AVMutableComposition()
        let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        try track?.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: voice, at: .zero)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-voice-\(UUID().uuidString).m4a")
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else { throw Failure.noAudio }
        session.outputURL = url
        session.outputFileType = .m4a
        let box = UncheckedBox(session)
        await withCheckedContinuation { continuation in box.value.exportAsynchronously { continuation.resume() } }
        guard box.value.status == .completed else { throw Failure.noAudio }
        return url
    }

    /// Words into caption lines: at most ~42 characters and 4 s, broken at pauses over 0.6 s and after . ? !
    static func lines(_ words: [(String, Double, Double)]) -> [RecCaption] {
        var result: [RecCaption] = []
        var text = "", start = 0.0, end = 0.0
        func flush() {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { result.append(RecCaption(start: start, end: end + 0.25, text: trimmed)) }
            text = ""
        }
        for (word, at, length) in words {
            if !text.isEmpty && (at - end > 0.6 || text.count + word.count > 42 || at + length - start > 4) { flush() }
            if text.isEmpty { start = at }
            text += (text.isEmpty ? "" : " ") + word
            end = at + length
            if let last = word.last, ".?!".contains(last) { flush() }
        }
        flush()
        // No overlaps once padded.
        for i in result.indices.dropLast() where result[i].end > result[i + 1].start { result[i].end = result[i + 1].start }
        return result
    }
}

/// Captions as a file next to the video (SRT for most players and sites, WebVTT for the web). Lines are moved
/// onto the exported video's own clock: the trimmed start is 0, speed-ups are squeezed, and a line said entirely
/// inside a cut or outside the trim is left out.
enum RecSubtitles {
    /// The lines on the exported timeline, in order.
    static func played(_ captions: [RecCaption], edit: RecEdit, duration: Double) -> [RecCaption] {
        let map = RecTimeMap(edit.timeSegments, duration: duration)
        let first = max(0, edit.trimStart)
        let last = edit.trimEnd > edit.trimStart ? min(edit.trimEnd, duration) : duration
        let zero = map.played(first)
        return captions.sorted { $0.start < $1.start }.compactMap { line in
            let start = max(line.start, first), end = min(line.end, last)
            guard end > start else { return nil }
            let from = map.played(start) - zero, to = map.played(end) - zero
            // Under a hundredth of a second left: the line was cut out.
            guard to - from >= 0.01 else { return nil }
            return RecCaption(id: line.id, start: from, end: to, text: line.text)
        }
    }

    /// "00:01:02,345" (SRT) or "00:01:02.345" (WebVTT).
    static func stamp(_ seconds: Double, separator: String) -> String {
        let total = Int((max(0, seconds) * 1000).rounded())
        let ms = total % 1000, s = total / 1000
        return String(format: "%02d:%02d:%02d%@%03d", s / 3600, s / 60 % 60, s % 60, separator, ms)
    }

    static func srt(_ lines: [RecCaption]) -> String {
        lines.enumerated().map { index, line in
            "\(index + 1)\n\(stamp(line.start, separator: ",")) --> \(stamp(line.end, separator: ","))\n\(clean(line.text))\n"
        }.joined(separator: "\n")
    }

    static func vtt(_ lines: [RecCaption]) -> String {
        "WEBVTT\n\n" + lines.map { line in
            "\(stamp(line.start, separator: ".")) --> \(stamp(line.end, separator: "."))\n\(clean(line.text, web: true))\n"
        }.joined(separator: "\n")
    }

    /// One line of text: a blank line would end the cue early, and WebVTT reads "-->", "<" and "&" as markup.
    private static func clean(_ text: String, web: Bool = false) -> String {
        var text = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        if web {
            text = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: "-->", with: "→")
        }
        return text.isEmpty ? " " : text
    }
}

final class UncheckedBox<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}
