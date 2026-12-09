// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
@preconcurrency import AVFoundation
import CoreImage
import CryptoKit
import Foundation
import ImageIO
import Testing
@testable import Nabiz

/// File fingerprints, two-factor codes and the video tools, on real files.
struct VideoHashTOTPTests {
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-video-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: Hash

    @Test func hashesFilesAndReadsPastedHashes() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let empty = folder.appendingPathComponent("empty.bin"), abc = folder.appendingPathComponent("abc.txt")
        try Data().write(to: empty)
        try Data("abc".utf8).write(to: abc)
        #expect(try FileHash.of(empty, .sha256) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(try FileHash.of(abc, .sha256) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(try FileHash.of(abc, .md5) == "900150983cd24fb0d6963f7d28e17f72")
        #expect(try FileHash.of(abc, .sha1) == "a9993e364706816aba3e25717850c26c9cd0d89d")
        // Bigger than one 4 MB piece.
        let big = folder.appendingPathComponent("big.bin")
        let bytes = Data((0..<(9 << 20)).map { UInt8($0 % 251) })
        try bytes.write(to: big)
        #expect(try FileHash.of(big, .sha256) == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        #expect(try FileHash.of(big, .sha512).count == 128)

        let sha = "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD"
        #expect(FileHash.expected(sha)?.kind == .sha256)
        #expect(FileHash.expected("sha256: \(sha)")?.hex == sha.lowercased())
        #expect(FileHash.expected("\(sha.lowercased())  abc.txt")?.hex == sha.lowercased())
        #expect(FileHash.expected("ba7816bf 8f01cfea 414140de 5dae2223 b00361a3 96177a9c b410ff61 f20015ad")?.kind == .sha256)
        #expect(FileHash.expected("900150983cd24fb0d6963f7d28e17f72")?.kind == .md5)
        #expect(FileHash.expected("hello world") == nil)
        #expect(FileHash.expected("12345") == nil)
        #expect(FileHash.listing([("a", "1"), ("b", "2")]) == "1  a\n2  b")
    }

    // MARK: 2FA

    @Test func makesTheRFCCodes() throws {
        // RFC 6238's test key, "12345678901234567890", in base32.
        let key = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        var otp = try #require(TOTP.parse(key))
        otp.digits = 8
        #expect(otp.code(at: Date(timeIntervalSince1970: 59)) == "94287082")
        #expect(otp.code(at: Date(timeIntervalSince1970: 1_111_111_109)) == "07081804")
        #expect(otp.code(at: Date(timeIntervalSince1970: 2_000_000_000)) == "69279037")
        otp.digits = 6
        #expect(otp.code(at: Date(timeIntervalSince1970: 59)) == "287082")
        #expect(otp.secondsLeft(at: Date(timeIntervalSince1970: 59)) == 1)
        #expect(TOTP.spaced("287082") == "287 082")
        // Lowercase, spaces and padding, as sites show keys.
        #expect(TOTP.parse("gezd gnbv gy3t qojq gezd gnbv gy3t qojq") == TOTP.parse(key))
        #expect(TOTP.parse("hello world") == nil)
        #expect(TOTP.parse("ABCD") == nil)
    }

    @Test func readsSetupLinks() throws {
        let link = "otpauth://totp/GitHub:ata%40example.com?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=GitHub&digits=8&period=30&algorithm=SHA1"
        let otp = try #require(TOTP.parse(link))
        #expect(otp.issuer == "GitHub" && otp.account == "ata@example.com" && otp.digits == 8)
        #expect(otp.code(at: Date(timeIntervalSince1970: 59)) == "94287082")
        // RFC 6238's SHA-256 key is 32 bytes.
        let sha256Key = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA"
        let strong = try #require(TOTP.parse("otpauth://totp/x?secret=\(sha256Key)&algorithm=SHA256&digits=8"))
        #expect(strong.code(at: Date(timeIntervalSince1970: 59)) == "46119246")
        #expect(TOTP.parse("otpauth://hotp/x?secret=GEZDGNBVGY3TQOJQ") == nil)
        #expect(TOTP.parse("otpauth://totp/x") == nil)
    }

    @Test func readsASetupQRCode() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = "otpauth://totp/Site:me?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=Site"
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(link.utf8)]))
        let code = try #require(filter.outputImage).transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let padded = code.composited(over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -60, dy: -60)))
        let image = try #require(CIContext().createCGImage(padded, from: padded.extent))
        let url = folder.appendingPathComponent("qr.png")
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let codes = try ImageTools.readCodes(url)
        #expect(codes == [link])
        #expect(TOTP.parse(codes[0])?.issuer == "Site")
    }

    // MARK: Video

    /// A busy picture that changes every frame (hard to compress, like a real video), with a tone when `sound`.
    private static func video(in folder: URL, seconds: Int = 3, width: Int = 1280, height: Int = 720, sound: Bool = true,
                              turned: Bool = false) async throws -> URL {
        let picture = folder.appendingPathComponent("picture.mov")
        let writer = try AVAssetWriter(outputURL: picture, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 20_000_000],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        // Filmed holding the phone upright: stored on its side, shown turned.
        if turned { input.transform = CGAffineTransform(rotationAngle: .pi / 2) }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        var seed: UInt32 = 7
        for frame in 0..<(seconds * 30) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let row = CVPixelBufferGetBytesPerRow(pixels)
            let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                for x in stride(from: 0, to: width, by: 1) {
                    seed = seed &* 1_103_515_245 &+ 12345
                    let offset = y * row + x * 4
                    base[offset] = UInt8(truncatingIfNeeded: (x + frame * 8) ^ y)
                    base[offset + 1] = UInt8(truncatingIfNeeded: seed >> 16)
                    base[offset + 2] = UInt8(truncatingIfNeeded: y + frame * 4)
                    base[offset + 3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard sound else { return picture }

        let tone = folder.appendingPathComponent("tone.caf")
        // The file is finished only once it's let go.
        do {
            let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
            let file = try AVAudioFile(forWriting: tone, settings: format.settings)
            let frames = AVAudioFrameCount(44_100 * seconds)
            let samples = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
            samples.frameLength = frames
            for channel in 0..<2 {
                for i in 0..<Int(frames) { samples.floatChannelData![channel][i] = sin(Float(i) * 2 * .pi * 440 / 44_100) * 0.3 }
            }
            try file.write(from: samples)
        }

        let composition = AVMutableComposition()
        // The assets are kept: a track can't be copied once its asset is gone.
        let pictureAsset = AVURLAsset(url: picture), toneAsset = AVURLAsset(url: tone)
        let videoTrack = try await pictureAsset.loadTracks(withMediaType: .video)[0]
        let audioTrack = try await toneAsset.loadTracks(withMediaType: .audio)[0]
        let videoRange = try await videoTrack.load(.timeRange), audioRange = try await audioTrack.load(.timeRange)
        let videoCopy = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
        try videoCopy.insertTimeRange(videoRange, of: videoTrack, at: .zero)
        videoCopy.preferredTransform = try await videoTrack.load(.preferredTransform)
        try composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(audioRange, of: audioTrack, at: .zero)
        let both = folder.appendingPathComponent("clip.mov")
        let session = try #require(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
        session.outputURL = both
        session.outputFileType = .mov
        let box = VideoTools.Box(session)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in box.value.exportAsynchronously { done.resume() } }
        #expect(session.status == .completed, "\(String(describing: session.error))")
        return both
    }

    @Test func plansSizesAndBitrates() throws {
        let phone = VideoTools.Info(seconds: 60, width: 2160, height: 3840, pixelSize: CGSize(width: 3840, height: 2160), fps: 60,
                                    videoBitrate: 45_000_000, hasAudio: true, channels: 2)
        let smaller = VideoTools.smallerPlan(phone)
        #expect(smaller.width == 1920 && smaller.height == 1080 && smaller.fps == 60)
        #expect(smaller.videoBitrate < 10_000_000 && smaller.audioBitrate == 128_000)
        // 25 MB for a minute: about 3.1 Mbit/s, still full HD.
        let fit = try VideoTools.fitPlan(phone, under: 25_000_000)
        #expect(fit.fps == 30 && fit.videoBitrate > 2_500_000 && fit.videoBitrate < 3_200_000)
        // 2 MB for a minute: small picture, low sound.
        let tiny = try VideoTools.fitPlan(phone, under: 2_000_000)
        #expect(tiny.width < 1000 && tiny.audioBitrate == 64_000)
        #expect(throws: FileToolError.self) { try VideoTools.fitPlan(phone, under: 500_000) }
        #expect(VideoTools.scaled(CGSize(width: 1001, height: 563), longSide: 4000) == (1002, 564))
    }

    @Test func compressesFitsAndTurnsIntoAGIF() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let clip = try await Self.video(in: folder)
        #expect(VideoTools.isVideo(clip) && !VideoTools.isVideo(folder.appendingPathComponent("a.png")))
        #expect(FileTools.Selection([clip]).videos == [clip])
        let source = try await VideoTools.info(clip)
        #expect(source.width == 1280 && source.height == 720 && source.hasAudio && abs(source.seconds - 3) < 0.1)

        let small = folder.appendingPathComponent("small.mp4")
        let made = try await VideoTools.compress(clip, output: small)
        #expect(made.after < made.before)
        let smallInfo = try await VideoTools.info(small)
        #expect(smallInfo.width == 1280 && smallInfo.hasAudio && abs(smallInfo.seconds - 3) < 0.15)

        let limit: Int64 = 400_000
        let fitted = folder.appendingPathComponent("fit.mp4")
        let fit = try await VideoTools.fit(clip, under: limit, output: fitted)
        #expect(fit.after <= limit)
        let fitInfo = try await VideoTools.info(fitted)
        #expect(fitInfo.hasAudio && fitInfo.fps <= 31 && abs(fitInfo.seconds - 3) < 0.15)
        await #expect(throws: FileToolError.self) { try await VideoTools.fit(small, under: 50_000_000, output: folder.appendingPathComponent("x.mp4")) }

        let gif = folder.appendingPathComponent("clip.gif")
        let animation = try await VideoTools.gif(clip, output: gif)
        #expect(!animation.cut)
        let gifSource = try #require(CGImageSourceCreateWithURL(gif as CFURL, nil))
        #expect(CGImageSourceGetCount(gifSource) == 36)
        let properties = CGImageSourceCopyPropertiesAtIndex(gifSource, 0, nil) as? [CFString: Any]
        #expect(properties?[kCGImagePropertyPixelWidth] as? Int == 640)
    }

    @Test func takesTheSoundOutAndOff() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let clip = try await Self.video(in: folder, seconds: 2, width: 320, height: 240)
        let sound = folder.appendingPathComponent("sound.m4a")
        try await VideoTools.extractAudio(clip, output: sound)
        let soundTracks = try await AVURLAsset(url: sound).loadTracks(withMediaType: .audio)
        #expect(soundTracks.count == 1)

        let quiet = folder.appendingPathComponent("quiet.mov")
        try await VideoTools.removeAudio(clip, output: quiet)
        let quietAsset = AVURLAsset(url: quiet)
        let quietAudio = try await quietAsset.loadTracks(withMediaType: .audio)
        let quietVideo = try await quietAsset.loadTracks(withMediaType: .video)
        #expect(quietAudio.isEmpty && quietVideo.count == 1)
        await #expect(throws: FileToolError.self) { try await VideoTools.removeAudio(quiet, output: folder.appendingPathComponent("again.mov")) }
        await #expect(throws: FileToolError.self) { try await VideoTools.extractAudio(quiet, output: folder.appendingPathComponent("none.m4a")) }
    }

    // MARK: Trim

    @Test func readsThePartToKeep() {
        typealias Range = VideoTools.TrimRange
        #expect(Range.parse("0:10-0:45") == Range(start: 10, end: 45))
        #expect(Range.parse("1:02:03-1:05:00") == Range(start: 3723, end: 3900))
        #expect(Range.parse("10-45") == Range(start: 10, end: 45))
        #expect(Range.parse("-0:30") == Range(start: nil, end: 30))
        #expect(Range.parse("1:00-") == Range(start: 60, end: nil))
        #expect(Range.parse("  0:10 - 0:45 ") == Range(start: 10, end: 45))
        #expect(Range.parse("0:10 – 0:45") == Range(start: 10, end: 45))
        #expect(Range.parse("kırp 0:10-0:45") == Range(start: 10, end: 45))
        #expect(Range.parse("KIRP -0:30") == Range(start: nil, end: 30))
        #expect(Range.parse("trim 1:00-") == Range(start: 60, end: nil))
        #expect(Range.parse("cut 90-120") == Range(start: 90, end: 120))
        // "." is ":" (Turkish times), so "1.30" is a minute and a half, never 1.3 seconds.
        #expect(Range.parse("1.30-2.00") == Range(start: 90, end: 120))
        #expect(Range.parse("0:01.30-0:02:00") == Range(start: 90, end: 120))
        // Not a part of a video.
        for text in ["", "-", "kırp", "trim -", "0:30", "1.5-3", "1:5-2", "0:60-1:00", "1-2-3", "a-b", "25mb", "1:2:3:4-5",
                     "watermark 1-2", "1,5-3", "١-٢"] {
            #expect(Range.parse(text) == nil, "\(text)")
        }
        // The end before the start parses, so the row can say why.
        let backwards = Range.parse("0:45-0:10")
        #expect(backwards?.isEmpty == true && Range.parse("0:10-0:10")?.isEmpty == true)
        #expect(Range.parse("0:10-0:45")?.isEmpty == false && Range.parse("-0:30")?.isEmpty == false)
        #expect(Range(start: 10, end: 45).label == "0:10 – 0:45" && Range.clock(3723) == "1:02:03" && Range.clock(59.6) == "1:00")
        #expect(Range.fileNote(start: 10, end: 3723) == "0.10-1.02.03")
    }

    @Test func fitsThePartToTheVideo() throws {
        typealias Range = VideoTools.TrimRange
        let bounds = try Range(start: 10, end: 45).bounds(duration: 60)
        #expect(bounds.start == 10 && bounds.end == 45)
        // An end past the video stops at its end; open ends reach the start and the end.
        #expect(try Range(start: 30, end: 500).bounds(duration: 60) == (30, 60))
        #expect(try Range(start: nil, end: 20).bounds(duration: 60) == (0, 20))
        #expect(try Range(start: 50, end: nil).bounds(duration: 60) == (50, 60))
        #expect(throws: FileToolError.trimEmpty) { try Range(start: 45, end: 10).bounds(duration: 60) }
        #expect(throws: FileToolError.trimEmpty) { try Range(start: 10, end: 10).bounds(duration: 60) }
        #expect(throws: FileToolError.trimOutside("1:00")) { try Range(start: 60, end: 90).bounds(duration: 60) }
        #expect(throws: FileToolError.trimOutside("1:00")) { try Range(start: 75, end: nil).bounds(duration: 60) }
        #expect(throws: FileToolError.trimWhole) { try Range(start: nil, end: 300).bounds(duration: 60) }
        #expect(throws: FileToolError.trimWhole) { try Range(start: 0, end: nil).bounds(duration: 60) }
        #expect(VideoTools.trimmedExtension(for: URL(fileURLWithPath: "/a/b.MP4")) == "mp4")
        #expect(VideoTools.trimmedExtension(for: URL(fileURLWithPath: "/a/b.avi")) == "mov")
    }

    @Test func trimsAVideoWithoutWritingItAgain() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let clip = try await Self.video(in: folder, seconds: 4, width: 320, height: 240, turned: true)
        let source = try await VideoTools.info(clip)
        #expect(source.width == 240 && source.height == 320)

        let range = try #require(VideoTools.TrimRange.parse("kırp 0:01-0:03"))
        let made = try await FileJobs.trimVideo(clip, range) { _ in }
        let output = try #require(made.outputs.first)
        #expect(output.lastPathComponent == "clip (0.01-0.03).mov" && output != clip)
        let trimmed = try await VideoTools.info(output)
        #expect(abs(trimmed.seconds - 2) < 0.2, "\(trimmed.seconds)")
        // Still turned the right way, with its sound, and the original untouched.
        #expect(trimmed.width == 240 && trimmed.height == 320 && trimmed.hasAudio)
        #expect(abs(try await VideoTools.info(clip).seconds - 4) < 0.1)

        // The same part again: a second file, never over the first.
        let again = try await FileJobs.trimVideo(clip, range) { _ in }
        #expect(again.outputs.first?.lastPathComponent == "clip (0.01-0.03) 2.mov")
        // The end past the video stops at the end.
        let rest = try await FileJobs.trimVideo(clip, VideoTools.TrimRange(start: 3, end: 600)) { _ in }
        let restInfo = try await VideoTools.info(try #require(rest.outputs.first))
        #expect(abs(restInfo.seconds - 1) < 0.2, "\(restInfo.seconds)")
        await #expect(throws: FileToolError.trimOutside("0:04")) {
            try await FileJobs.trimVideo(clip, VideoTools.TrimRange(start: 10, end: 20)) { _ in }
        }
    }
}
