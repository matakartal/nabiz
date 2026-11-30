// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AVFoundation
import Observation

/// Reads the page aloud with the Mac's own voices, verse by verse, saying which verse it's on so the page can mark
/// it and keep it in sight. Nothing leaves the Mac.
@MainActor
@Observable
final class ReaderSpeech {
    static let shared = ReaderSpeech()

    /// One thing to say: a verse's Arabic or its translation.
    struct Line: Equatable {
        let verse: ReaderVerse
        let text: String
        let language: String
    }

    private(set) var current: ReaderVerse?
    private(set) var paused = false
    var speaking: Bool { current != nil }

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var lines: [Line] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var delegate: Delegate?

    init() {
        let delegate = Delegate { [weak self] in self?.next() }
        self.delegate = delegate
        synthesizer.delegate = delegate
    }

    static let rates: [(title: String, value: Float)] = [
        (L("Yavaş", "Slow"), AVSpeechUtteranceDefaultSpeechRate * 0.8),
        (L("Normal", "Normal"), AVSpeechUtteranceDefaultSpeechRate),
        (L("Hızlı", "Fast"), AVSpeechUtteranceDefaultSpeechRate * 1.2),
    ]

    /// Starts reading these lines from the first.
    func start(_ lines: [Line]) {
        stop()
        guard !lines.isEmpty else { return }
        self.lines = lines
        index = 0
        speak()
    }

    func pauseOrResume() {
        guard speaking else { return }
        if paused {
            synthesizer.continueSpeaking()
        } else {
            synthesizer.pauseSpeaking(at: .word)
        }
        paused.toggle()
    }

    func stop() {
        lines = []
        index = 0
        current = nil
        paused = false
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    private func speak() {
        guard lines.indices.contains(index) else {
            stop()
            return
        }
        let line = lines[index]
        current = line.verse
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = AVSpeechSynthesisVoice(language: line.language)
        let rates = Self.rates
        utterance.rate = rates[min(max(Prefs.int(Prefs.readingSpeechRate), 0), rates.count - 1)].value
        utterance.postUtteranceDelay = 0.25
        synthesizer.speak(utterance)
    }

    private func next() {
        // A stop clears the lines; its "finished" must not start the next one.
        guard !lines.isEmpty else { return }
        index += 1
        speak()
    }

    /// The lines of a page, from a verse on: each verse's Arabic first when asked for and shown, then its translation.
    static func lines(_ sections: [ReaderSection], from start: ReaderVerse?, original: Book?, family: BookID.Family) -> [Line] {
        let language = family.reading.rawValue.hasSuffix("-tr") ? "tr-TR" : "en-US"
        let arabic = Prefs.bool(Prefs.readingSpeakArabic)
        var result: [Line] = []
        for section in sections {
            for verse in section.verses {
                let place = ReaderVerse(chapter: section.chapter, verse: verse.n)
                if let start, place < start { continue }
                if arabic, let original, original.chapters.indices.contains(section.chapter),
                   let text = original.chapters[section.chapter].verses.first(where: { $0.n == verse.n })?.t {
                    result.append(Line(verse: place, text: text, language: "ar-SA"))
                }
                result.append(Line(verse: place, text: ReaderComposer.words(verse), language: language))
            }
        }
        return result
    }

    /// AVSpeechSynthesizer's callbacks come on its own queue; this brings "finished" back to the main thread.
    private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        let finished: @MainActor () -> Void
        init(finished: @escaping @MainActor () -> Void) { self.finished = finished }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            Task { @MainActor in self.finished() }
        }
    }
}
