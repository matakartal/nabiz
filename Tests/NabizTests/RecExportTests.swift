// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AVFoundation
import Foundation
import Testing
@testable import Nabiz

/// The recording editor's export: codecs, social sizes, caption files and the microphone clean-up.
@MainActor
@Suite("Recording export")
struct RecExportTests {
    private func meta(width: Int = 1440, height: Int = 900, duration: Double = 30) -> RecMeta {
        RecMeta(id: UUID(), created: Date(), duration: duration, width: width, height: height, scale: 2, track: RecTrack(), edit: RecEdit())
    }

    @Test func codecPicksPresetAndFile() {
        #expect(RecExport.Codec.h264.preset == AVAssetExportPresetHighestQuality)
        #expect(RecExport.Codec.hevc.preset == AVAssetExportPresetHEVCHighestQuality)
        #expect(RecExport.Codec.prores.preset == AVAssetExportPresetAppleProRes422LPCM)
        #expect(RecExport.Codec.h264.fileType == .mp4 && RecExport.Codec.h264.fileExtension == "mp4")
        #expect(RecExport.Codec.hevc.fileType == .mp4 && RecExport.Codec.hevc.fileExtension == "mp4")
        #expect(RecExport.Codec.prores.fileType == .mov && RecExport.Codec.prores.fileExtension == "mov")
        #expect(RecExport.Codec.prores.container == "MOV")
    }

    @Test func savedVideoOptionsFallBackToStandard() {
        #expect(RecExport.VideoOptions.read(codec: "hevc", fps: 30) == RecExport.VideoOptions(codec: .hevc, fps: 30))
        #expect(RecExport.VideoOptions.read(codec: nil, fps: 0) == .standard)
        #expect(RecExport.VideoOptions.read(codec: "av1", fps: 25) == .standard)
        #expect(RecExport.VideoOptions.standard == RecExport.VideoOptions(codec: .h264, fps: 60))
    }

    @Test func sizesIncludeSevenTwenty() {
        var edit = RecEdit()
        edit.style = RecStyle()
        edit.style.padding = 0
        edit.style.aspect = "16:9"
        let plan = RecPlan(meta: meta(width: 2880, height: 1620), edit: edit, maxWidth: RecExport.Kind.sd.maxWidth)
        #expect(plan.output == CGSize(width: 1280, height: 720))
    }

    @Test func socialPresetsComeOutAtTheirExactSize() {
        for social in RecExport.Social.allCases {
            // A small recording and a big one, padded or not: the frame is the site's size either way.
            for (width, height, padding) in [(1200, 800, 0.07), (3456, 2234, 0.0), (900, 1600, 0.1)] {
                var edit = RecEdit()
                edit.style = RecStyle()
                edit.style.padding = padding
                edit.style.aspect = social.aspect
                let plan = RecPlan(meta: meta(width: width, height: height), edit: edit, maxWidth: nil, size: social.size)
                #expect(plan.output == social.size)
                #expect(plan.content.width <= plan.output.width + 1 && plan.content.height <= plan.output.height + 1)
            }
        }
        #expect(RecExport.Social.vertical.size == CGSize(width: 1080, height: 1920))
        #expect(RecExport.Social.square.aspect == "1:1")
    }

    @Test func timestampsInBothFormats() {
        #expect(RecSubtitles.stamp(62.345, separator: ",") == "00:01:02,345")
        #expect(RecSubtitles.stamp(3723.5, separator: ".") == "01:02:03.500")
        #expect(RecSubtitles.stamp(-1, separator: ",") == "00:00:00,000")
        #expect(RecSubtitles.stamp(0.9996, separator: ",") == "00:00:01,000")
    }

    @Test func captionFilesLookRight() {
        let lines = [RecCaption(start: 1, end: 2.5, text: "Hello"), RecCaption(start: 3, end: 4, text: "a <b> & c --> d")]
        #expect(RecSubtitles.srt(lines) == "1\n00:00:01,000 --> 00:00:02,500\nHello\n\n2\n00:00:03,000 --> 00:00:04,000\na <b> & c --> d\n")
        #expect(RecSubtitles.vtt(lines) == "WEBVTT\n\n00:00:01.000 --> 00:00:02.500\nHello\n\n00:00:03.000 --> 00:00:04.000\na &lt;b> &amp; c → d\n")
    }

    @Test func captionsFollowTrimCutsAndSpeedUps() {
        var edit = RecEdit()
        edit.trimStart = 2
        edit.trimEnd = 20
        edit.cuts = [RecCut(start: 5, end: 7)]
        edit.speeds = [RecSpeed(start: 10, end: 14, rate: 2)]
        let captions = [
            RecCaption(start: 0, end: 1, text: "before the trim"),
            RecCaption(start: 1, end: 3, text: "across the trim"),
            RecCaption(start: 5.5, end: 6.5, text: "inside the cut"),
            RecCaption(start: 8, end: 9, text: "after the cut"),
            RecCaption(start: 10, end: 12, text: "sped up"),
            RecCaption(start: 21, end: 22, text: "after the end"),
        ]
        let out = RecSubtitles.played(captions, edit: edit, duration: 30)
        #expect(out.map(\.text) == ["across the trim", "after the cut", "sped up"])
        // 2…3 from the trimmed start; 8…9 is 6…7 minus the 2 s cut; 10…12 at 2× plays in 1 s.
        #expect(abs(out[0].start) < 0.001 && abs(out[0].end - 1) < 0.001)
        #expect(abs(out[1].start - 4) < 0.001 && abs(out[1].end - 5) < 0.001)
        #expect(abs(out[2].start - 6) < 0.001 && abs(out[2].end - 7) < 0.001)
    }

    @Test func cleanMicDecodesOffWhenMissing() throws {
        let style = try JSONDecoder().decode(RecStyle.self, from: Data("{}".utf8))
        #expect(style.cleanMic == false)
        var on = RecStyle()
        on.cleanMic = true
        let back = try JSONDecoder().decode(RecStyle.self, from: JSONEncoder().encode(on))
        #expect(back.cleanMic)
    }

    // MARK: Voice clean-up

    private func rms(_ samples: ArraySlice<Float>) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
    }

    @Test func roomNoiseIsTurnedDown() {
        var cleaner = RecVoiceCleaner(sampleRate: 48_000)
        var generator = SystemRandomNumberGenerator()
        // About −58 dBFS of hiss: what a quiet room sounds like between words.
        var noise = (0..<48_000).map { _ in Float.random(in: -0.002...0.002, using: &generator) }
        let before = rms(noise[24_000...])
        cleaner.process(&noise)
        let after = rms(noise[24_000...])
        #expect(20 * log10(after / before) < -10)
    }

    @Test func speechLevelPassesUntouched() {
        var cleaner = RecVoiceCleaner(sampleRate: 48_000)
        // A 1 kHz tone at −20 dBFS stands in for a voice.
        var tone = (0..<48_000).map { Float(0.1 * sin(2 * Double.pi * 1000 * Double($0) / 48_000)) }
        let before = rms(tone[24_000...])
        cleaner.process(&tone)
        let after = rms(tone[24_000...])
        #expect(abs(20 * log10(after / before)) < 0.5)
        #expect(cleaner.currentGain > 0.99)
    }

    @Test func steadyOffsetIsRemoved() {
        var cleaner = RecVoiceCleaner(sampleRate: 44_100)
        var dc = [Float](repeating: 0.5, count: 44_100)
        cleaner.process(&dc)
        let tail = dc[22_050...]
        #expect(abs(tail.reduce(0, +) / Float(tail.count)) < 0.001)
    }

    @Test func gainIsGentleAndBounded() {
        #expect(RecVoiceCleaner.gain(level: 0.5) == 1)
        #expect(RecVoiceCleaner.gain(level: RecVoiceCleaner.threshold) == 1)
        let quiet = RecVoiceCleaner.gain(level: RecVoiceCleaner.threshold / 2)
        #expect(quiet < 1 && quiet > 0.3)
        // Never more than the floor, however quiet.
        #expect(abs(20 * log10(RecVoiceCleaner.gain(level: 0)) - RecVoiceCleaner.floorDB) < 0.01)
        let filter = RecVoiceCleaner.Biquad.highPass(cutoff: 80, sampleRate: 48_000)
        // A high-pass lets nothing through at 0 Hz: b0 + b1 + b2 is 0.
        #expect(abs(filter.b0 + filter.b1 + filter.b2) < 1e-6)
    }
}
