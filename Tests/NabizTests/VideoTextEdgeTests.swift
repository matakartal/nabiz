// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
@preconcurrency import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import Nabiz

/// Edge cases of the text, hash, 2FA and video tools: the RFC's other keys, pasted hashes in other shapes, links
/// whose values carry "+" or "&", turned videos and videos whose sound runs longer than the picture.
struct VideoTextEdgeTests {
    // MARK: 2FA

    @Test func makesTheRFCCodesForEveryAlgorithm() throws {
        // RFC 6238 appendix B: a 32-byte key for SHA-256, a 64-byte one for SHA-512.
        let sha256 = Data("12345678901234567890123456789012".utf8)
        let sha512 = Data("1234567890123456789012345678901234567890123456789012345678901234".utf8)
        let a = TOTP(secret: sha256, digits: 8, algorithm: .sha256), b = TOTP(secret: sha512, digits: 8, algorithm: .sha512)
        #expect(a.code(at: Date(timeIntervalSince1970: 1_111_111_109)) == "68084774")
        #expect(a.code(at: Date(timeIntervalSince1970: 20_000_000_000)) == "77737706")
        #expect(b.code(at: Date(timeIntervalSince1970: 59)) == "90693936")
        #expect(b.code(at: Date(timeIntervalSince1970: 1_234_567_890)) == "93441116")
        // A 60-second code is the 30-second one of half the time.
        let key = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        let slow = try #require(TOTP.parse("otpauth://totp/x?secret=\(key)&period=60&algorithm=sha512&digits=7"))
        #expect(slow.period == 60 && slow.digits == 7 && slow.algorithm == .sha512)
        #expect(slow.code(at: Date(timeIntervalSince1970: 119)).count == 7)
        let thirty = try #require(TOTP.parse(key))
        #expect(TOTP(secret: thirty.secret, period: 60).code(at: Date(timeIntervalSince1970: 119)) == thirty.code(at: Date(timeIntervalSince1970: 59)))
        #expect(TOTP(secret: thirty.secret, period: 60).secondsLeft(at: Date(timeIntervalSince1970: 119)) == 1)
        // Padding, tabs or a line break in a pasted key.
        #expect(TOTP.parse("GEZDGNBVGY3TQOJQ GEZDGNBVGY3TQOJQ====") == thirty)
        #expect(TOTP.parse("GEZDGNBVGY3TQOJQ\nGEZDGNBVGY3TQOJQ") == thirty)
    }

    // MARK: Hash

    @Test func readsHashesPastedInOtherShapes() {
        let hex = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        // As macOS's `shasum -b` and `openssl dgst` / BSD `sha256` print them.
        #expect(FileHash.expected("\(hex) *abc.txt")?.hex == hex)
        #expect(FileHash.expected("SHA256 (abc.txt) = \(hex)")?.hex == hex)
        #expect(FileHash.expected("SHA2-256(abc.txt)= \(hex)")?.hex == hex)
        #expect(FileHash.expected("\(hex.uppercased())\r\n")?.hex == hex)
    }

    // MARK: Text

    @Test func findsWhereJSONBreaksAfterWideLetters() throws {
        // "ü" and the emoji are one column each, as they are seen.
        let plain = try #require(TextTools.jsonProblem("{\"ab\": 1,,}"))
        #expect(TextTools.jsonProblem("{\"ü😀\": 1,,}") == plain)
        let lf = try #require(TextTools.jsonProblem("{\n  \"a\": x\n}"))
        #expect(lf.line == 2)
        #expect(TextTools.jsonProblem("{\r\n  \"a\": x\r\n}") == lf)
        let unicodeLine = try #require(TextTools.jsonProblem("{\"ğğğ\": 1,\n  \"b\": x}"))
        #expect(unicodeLine.line == 2 && unicodeLine.column == lf.column)
        #expect(LauncherModel.around(lf, in: "{\r\n  \"a\": x\r\n}") == "{\n  \"a\": x\n       ^\n}")
    }

    @Test func windowsLineBreaksCountAsLines() throws {
        // Text copied from a Windows file ends its lines with "\r\n", one Character in Swift.
        let lines = try #require(TextTools.diff("a\r\nb\r\nc", "a\r\nB\r\nc"))
        #expect(lines.map(\.kind) == [.same, .removed, .added, .same])
        #expect(lines[1] == .init(kind: .removed, text: "b", number: 2))
        let found = TextTools.runRegex(.init(pattern: "c", flags: "", replacement: nil, subject: nil), on: "a\r\nb\r\nc")
        #expect(found == .matches([.init(text: "c", groups: [], line: 3)], total: 1, replaced: nil))
    }

    @Test func readsJSONPathsIntoLists() throws {
        let object = try #require(TextTools.jsonObject(#"{"a":[{"b":1},{"b":[true,null]}],"c d":{"0":"zero"}}"#))
        #expect(TextTools.jsonValue(at: "$.a[0].b", in: object) as? Int == 1)
        #expect(TextTools.jsonValue(at: "$.a[-1].b[0]", in: object) as? Bool == true)
        #expect(TextTools.jsonValue(at: "$.a[1].b[1]", in: object) is NSNull)
        #expect(TextTools.jsonValue(at: #"$["c d"]["0"]"#, in: object) as? String == "zero")
        #expect(TextTools.jsonValue(at: "$.a[5]", in: object) == nil)
    }

    @Test func replacesWithGroupsAndFlags() {
        let swap = TextTools.runRegex(.init(pattern: #"(\w+) (\w+)"#, flags: "", replacement: "$2 $1", subject: nil), on: "hello world")
        #expect(swap == .matches([.init(text: "hello world", groups: ["hello", "world"], line: 1)], total: 1, replaced: "world hello"))
        if case .matches(_, _, let replaced) = TextTools.runRegex(.init(pattern: "a", flags: "gi", replacement: "x", subject: nil), on: "AaBa") {
            #expect(replaced == "xxBx")
        } else { Issue.record("expected matches") }
        if case .matches(_, _, let replaced) = TextTools.runRegex(.init(pattern: #"(\d)"#, flags: "g", replacement: #"\1\1"#, subject: nil), on: "a1b2") {
            #expect(replaced == "a11b22")
        } else { Issue.record("expected matches") }
        let query = TextTools.regexQuery("s/(\\d+)/[$1]/g price 10 and 20")
        #expect(query == .init(pattern: #"(\d+)"#, flags: "g", replacement: "[$1]", subject: "price 10 and 20"))
    }

    @Test func keepsWhatALinksValuesMean() {
        // "%2B" is a plus sign and "%26" an ampersand; written bare they would turn into a space and a new parameter.
        #expect(TextTools.cleanURL("https://example.com/s?q=a%2Bb&utm_source=x") == "https://example.com/s?q=a%2Bb")
        #expect(TextTools.cleanURL("https://example.com/s?q=a%26b%3Dc&fbclid=1") == "https://example.com/s?q=a%26b%3Dc")
        #expect(TextTools.cleanURL("https://example.com/s?UTM_Source=x&id=1") == "https://example.com/s?id=1")
        #expect(TextTools.cleanURL("https://example.com/s?id=1&gclid=2#top") == "https://example.com/s?id=1#top")
    }

    // MARK: Video

    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-video-edge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A plain grey clip, stored `width`×`height` and turned by `transform`, as a phone films upright.
    private static func clip(_ url: URL, seconds: Double, width: Int, height: Int, transform: CGAffineTransform = .identity) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<Int(seconds * 30) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            memset(CVPixelBufferGetBaseAddress(pixels)!, Int32(frame * 3 % 255), CVPixelBufferGetDataSize(pixels))
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
    }

    @Test func aTurnedVideoStaysInPlaceWhenScaled() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // Stored 640×360, shown 360×640: a quarter turn moved back into view by the stored height.
        let upright = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0)
        let source = folder.appendingPathComponent("portrait.mov")
        try await Self.clip(source, seconds: 1, width: 640, height: 360, transform: upright)
        let output = folder.appendingPathComponent("half.mp4")
        try await VideoTools.transcode(source, plan: .init(width: 320, height: 180, videoBitrate: 500_000, audioBitrate: 0, fps: 30), output: output)
        let track = try #require(try await AVURLAsset(url: output).loadTracks(withMediaType: .video).first)
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let shown = CGRect(origin: .zero, size: size).applying(transform)
        #expect(shown.size == CGSize(width: 180, height: 320))
        #expect(shown.origin == .zero, "shown at \(shown.origin)")
    }

    @Test func dropsTheSoundWhenItRunsLongerThanThePicture() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let picture = folder.appendingPathComponent("picture.mov")
        try await Self.clip(picture, seconds: 1, width: 160, height: 120)
        let tone = folder.appendingPathComponent("tone.caf")
        do {
            let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
            let file = try AVAudioFile(forWriting: tone, settings: format.settings)
            let samples = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 2)!
            samples.frameLength = 44_100 * 2
            try file.write(from: samples)
        }
        let composition = AVMutableComposition()
        let pictureAsset = AVURLAsset(url: picture), toneAsset = AVURLAsset(url: tone)
        let videoTrack = try await pictureAsset.loadTracks(withMediaType: .video)[0]
        let audioTrack = try await toneAsset.loadTracks(withMediaType: .audio)[0]
        let videoRange = try await videoTrack.load(.timeRange), audioRange = try await audioTrack.load(.timeRange)
        try composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(videoRange, of: videoTrack, at: .zero)
        try composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(audioRange, of: audioTrack, at: .zero)
        let clip = folder.appendingPathComponent("clip.mov")
        let session = try #require(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
        session.outputURL = clip
        session.outputFileType = .mov
        let box = VideoTools.Box(session)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in box.value.exportAsynchronously { done.resume() } }
        #expect(session.status == .completed)

        let quiet = folder.appendingPathComponent("quiet.mov")
        try await VideoTools.removeAudio(clip, output: quiet)
        let asset = AVURLAsset(url: quiet)
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
    }

    @Test func aGIFPlaysAtItsOwnSpeed() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("short.mov")
        try await Self.clip(source, seconds: 2, width: 320, height: 240)
        let gif = folder.appendingPathComponent("short.gif")
        let made = try await VideoTools.gif(source, output: gif)
        let images = try #require(CGImageSourceCreateWithURL(gif as CFURL, nil))
        let count = CGImageSourceGetCount(images)
        var total = 0.0
        for index in 0..<count {
            let gifInfo = (CGImageSourceCopyPropertiesAtIndex(images, index, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            total += (gifInfo?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gifInfo?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0
        }
        #expect(abs(total - made.seconds) < 0.1, "plays \(total) s for \(made.seconds) s")
    }
}
