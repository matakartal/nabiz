// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
@preconcurrency import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Video tools on this Mac with AVFoundation: make a video smaller or get it under a size (H.264 MP4, which opens
/// everywhere), cut out a part of it, turn it into a GIF, take its sound out as M4A, or drop the sound. Each one writes
/// a new file.
enum VideoTools {
    static func isVideo(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .movie)
    }

    struct Info: Sendable {
        var seconds: Double
        /// As it's shown, turned the right way up.
        var width: Int
        var height: Int
        /// As the frames are stored, before turning.
        var pixelSize: CGSize
        var fps: Double
        var videoBitrate: Double
        var hasAudio: Bool
        var channels: Int
    }

    static func info(_ url: URL) async throws -> Info {
        let asset = AVURLAsset(url: url)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw FileToolError.noVideo }
        let (size, transform, fps, rate) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate)
        let shown = CGRect(origin: .zero, size: size).applying(transform).size
        let audio = try await asset.loadTracks(withMediaType: .audio).first
        var channels = 0
        if let audio, let format = try await audio.load(.formatDescriptions).first,
           let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
            channels = Int(description.pointee.mChannelsPerFrame)
        }
        return Info(seconds: try await asset.load(.duration).seconds, width: Int(abs(shown.width).rounded()), height: Int(abs(shown.height).rounded()),
                    pixelSize: size, fps: fps > 0 ? Double(fps) : 30, videoBitrate: Double(rate), hasAudio: audio != nil, channels: channels)
    }

    // MARK: Smaller

    /// How a video is written again.
    struct Plan: Equatable {
        /// Frame size as stored (before turning), even numbers.
        var width: Int
        var height: Int
        var videoBitrate: Int
        var audioBitrate: Int
        var fps: Double
    }

    /// Stored size scaled so its long side is at most `longSide`, never up, in even numbers.
    static func scaled(_ size: CGSize, longSide: Double) -> (Int, Int) {
        let scale = min(1, longSide / max(size.width, size.height, 1))
        func even(_ value: Double) -> Int { max(2, Int((value * scale / 2).rounded()) * 2) }
        return (even(size.width), even(size.height))
    }

    /// "Make smaller": full HD at most, a bitrate that keeps text and faces clear, and never above 60% of what it
    /// was, so it really shrinks.
    static func smallerPlan(_ info: Info) -> Plan {
        let (width, height) = scaled(info.pixelSize, longSide: 1920)
        let fps = min(info.fps, 60)
        var bitrate = Double(width * height) * 30 * 0.07 * (fps > 31 ? 1.35 : 1)
        if info.videoBitrate > 0 { bitrate = min(bitrate, info.videoBitrate * 0.6) }
        return Plan(width: width, height: height, videoBitrate: Int(max(bitrate, 250_000)),
                    audioBitrate: info.hasAudio ? 128_000 : 0, fps: fps)
    }

    /// "25mb": the bitrate the size leaves for this length, and a frame size that bitrate can keep sharp.
    static func fitPlan(_ info: Info, under limit: Int64) throws -> Plan {
        let seconds = max(info.seconds, 0.5)
        let budget = Double(limit) * 8 * 0.93 / seconds
        let audio = info.hasAudio ? (budget < 1_000_000 ? 64_000 : 128_000) : 0
        let video = budget - Double(audio)
        let least = 120_000.0
        guard video >= least else {
            throw FileToolError.limitTooSmall(FileTools.bytes(Int64((least + Double(audio)) * seconds / 8 / 0.93)))
        }
        let fps = min(info.fps, 30)
        // Enough bits for every pixel: about 0.08 a pixel a frame.
        let pixels = video / (fps * 0.08)
        let aspect = max(info.pixelSize.width, 1) / max(info.pixelSize.height, 1)
        let long = aspect >= 1 ? (pixels * aspect).squareRoot() : (pixels / aspect).squareRoot()
        let (width, height) = scaled(info.pixelSize, longSide: min(1920, max(320, long)))
        return Plan(width: width, height: height, videoBitrate: Int(video), audioBitrate: audio, fps: fps)
    }

    /// Writes the video again as an H.264 MP4 by the plan. `progress` gets 0…1 from a background queue.
    static func transcode(_ input: URL, plan: Plan, output: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let asset = AVURLAsset(url: input)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw FileToolError.noVideo }
        let transform = try await video.load(.preferredTransform)
        let duration = try await asset.load(.duration).seconds
        let audio = plan.audioBitrate > 0 ? try await asset.loadTracks(withMediaType: .audio).first : nil
        var channels = 2
        if let audio, let format = try await audio.load(.formatDescriptions).first,
           let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
            channels = min(2, max(1, Int(description.pointee.mChannelsPerFrame)))
        }

        let reader = try AVAssetReader(asset: asset)
        let videoOut = AVAssetReaderTrackOutput(track: video, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        videoOut.alwaysCopiesSampleData = false
        reader.add(videoOut)
        try? FileManager.default.removeItem(at: output)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: plan.width,
            AVVideoHeightKey: plan.height,
            AVVideoScalingModeKey: AVVideoScalingModeResizeAspectFill,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: plan.videoBitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                AVVideoExpectedSourceFrameRateKey: plan.fps,
                AVVideoAllowFrameReorderingKey: true,
            ] as [String: Any],
        ])
        // The turn also moves the picture back into view by the stored size; that move has to fit the new size.
        var turn = transform
        (turn.tx, turn.ty) = (0, 0)
        let turned = CGRect(x: 0, y: 0, width: plan.width, height: plan.height).applying(turn)
        (turn.tx, turn.ty) = (-turned.minX, -turned.minY)
        videoIn.transform = turn
        videoIn.expectsMediaDataInRealTime = false
        writer.add(videoIn)
        var pumps = [Pump(input: videoIn, output: videoOut, name: "video", maxFps: plan.fps, duration: duration, progress: progress)]

        if let audio {
            let pcm: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: channels,
                                      AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
                                      AVLinearPCMIsNonInterleaved: false]
            let audioOut = AVAssetReaderTrackOutput(track: audio, outputSettings: pcm)
            reader.add(audioOut)
            let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: channels,
                AVEncoderBitRateKey: min(plan.audioBitrate, channels == 1 ? 96_000 : 160_000),
            ])
            audioIn.expectsMediaDataInRealTime = false
            writer.add(audioIn)
            pumps.append(Pump(input: audioIn, output: audioOut, name: "audio", maxFps: 0, duration: duration, progress: nil))
        }

        guard reader.startReading() else { throw reader.error ?? FileToolError.unreadable(input.lastPathComponent) }
        guard writer.startWriting() else { throw writer.error ?? FileToolError.cantWrite(output.lastPathComponent) }
        writer.startSession(atSourceTime: .zero)
        let all = pumps
        let readerBox = Box(reader)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let group = DispatchGroup()
            for pump in all {
                group.enter()
                pump.start(reader: readerBox) { group.leave() }
            }
            group.notify(queue: .global()) { continuation.resume() }
        }
        if reader.status == .failed {
            writer.cancelWriting()
            throw reader.error ?? FileToolError.unreadable(input.lastPathComponent)
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: output)
            throw writer.error ?? FileToolError.cantWrite(output.lastPathComponent)
        }
    }

    /// Moves one track's samples from the reader to the writer on its own queue.
    private final class Pump: @unchecked Sendable {
        let input: AVAssetWriterInput
        let output: AVAssetReaderTrackOutput
        let queue: DispatchQueue
        let maxFps: Double
        let duration: Double
        let progress: (@Sendable (Double) -> Void)?
        private var done = false
        private var last: Double?
        private var reported = 0.0

        init(input: AVAssetWriterInput, output: AVAssetReaderTrackOutput, name: String, maxFps: Double, duration: Double,
             progress: (@Sendable (Double) -> Void)?) {
            self.input = input
            self.output = output
            queue = DispatchQueue(label: "nabiz.video.\(name)")
            self.maxFps = maxFps
            self.duration = duration
            self.progress = progress
        }

        func start(reader: Box<AVAssetReader>, finished: @escaping @Sendable () -> Void) {
            input.requestMediaDataWhenReady(on: queue) { [self] in
                while !done && input.isReadyForMoreMediaData {
                    guard let buffer = output.copyNextSampleBuffer() else {
                        finish(finished)
                        return
                    }
                    let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                    // Fewer frames than the source: drop the ones that come too soon after the last kept.
                    if maxFps > 0, time.isFinite {
                        if let last, time - last < 0.9 / maxFps { continue }
                        last = time
                    }
                    guard input.append(buffer) else {
                        reader.value.cancelReading()
                        finish(finished)
                        return
                    }
                    if let progress, duration > 0, time.isFinite, time / duration - reported >= 0.01 {
                        reported = time / duration
                        progress(min(1, reported))
                    }
                }
            }
        }

        private func finish(_ finished: @Sendable () -> Void) {
            guard !done else { return }
            done = true
            input.markAsFinished()
            finished()
        }
    }

    final class Box<Value>: @unchecked Sendable {
        let value: Value
        init(_ value: Value) { self.value = value }
    }

    /// "Make smaller". Throws `notSmaller` when it wouldn't save at least a tenth.
    static func compress(_ input: URL, output: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> (before: Int64, after: Int64) {
        let info = try await info(input)
        try await transcode(input, plan: smallerPlan(info), output: output, progress: progress)
        let before = FileTools.size(input), after = FileTools.size(output)
        guard Double(after) < Double(before) * 0.9 else {
            try? FileManager.default.removeItem(at: output)
            throw FileToolError.notSmaller
        }
        return (before, after)
    }

    /// Under `limit` bytes. One pass can miss by a little, so it tries again lower, up to twice.
    static func fit(_ input: URL, under limit: Int64, output: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws
        -> (before: Int64, after: Int64, plan: Plan) {
        let before = FileTools.size(input)
        guard before > limit else { throw FileToolError.alreadyThatSmall }
        let info = try await info(input)
        var plan = try fitPlan(info, under: limit)
        var smallest = Int64.max
        for attempt in 0..<3 {
            try await transcode(input, plan: plan, output: output) { progress((Double(attempt) + $0) / 3) }
            let after = FileTools.size(output)
            if after <= limit { return (before, after, plan) }
            smallest = min(smallest, after)
            let shrink = Double(limit) / Double(after) * 0.93
            plan.videoBitrate = Int(Double(plan.videoBitrate) * shrink)
            // Far over: the encoder couldn't hold the rate (busy pictures, film grain), so fewer pixels too.
            if Double(after) > Double(limit) * 1.15 {
                let longSide = Double(max(plan.width, plan.height)) * shrink.squareRoot()
                (plan.width, plan.height) = scaled(CGSize(width: plan.width, height: plan.height), longSide: max(240, longSide))
            }
            guard plan.videoBitrate >= 60_000 else { break }
        }
        try? FileManager.default.removeItem(at: output)
        throw FileToolError.limitTooSmall(FileTools.bytes(smallest))
    }

    // MARK: GIF

    /// A looping GIF: 12 frames a second, 640 px on the long side for short clips, smaller for longer ones; at most
    /// the first 30 seconds. Gives how many seconds it holds and whether the video was cut.
    static func gif(_ input: URL, output: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> (seconds: Double, cut: Bool) {
        let asset = AVURLAsset(url: input)
        guard try await !asset.loadTracks(withMediaType: .video).isEmpty else { throw FileToolError.noVideo }
        let duration = try await asset.load(.duration).seconds
        let length = min(duration, 30)
        let fps = length > 15 ? 10.0 : 12.0
        let side = length > 10 ? 480.0 : 640.0
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: side, height: side)
        let tolerance = CMTime(seconds: 0.5 / fps, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        let count = max(1, Int(length * fps))
        let times = (0..<count).map { CMTime(seconds: Double($0) / fps, preferredTimescale: 600) }
        try? FileManager.default.removeItem(at: output)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, count, nil) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary
        var previous: CGImage?
        var written = 0
        for await result in generator.images(for: times) {
            // A frame that can't be read repeats the one before, so the timing stays right.
            if let image = try? result.image { previous = image }
            if let previous { CGImageDestinationAddImage(destination, previous, frame) }
            written += 1
            if written % 6 == 0 { progress(Double(written) / Double(count)) }
        }
        guard previous != nil, CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: output)
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        return (length, duration > length + 0.05)
    }

    // MARK: Sound

    /// The sound alone, as an M4A.
    static func extractAudio(_ input: URL, output: URL) async throws {
        let asset = AVURLAsset(url: input)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw FileToolError.noAudio }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        try await export(session, to: output, as: .m4a)
    }

    /// The same video without its sound; the picture is copied as it is, so nothing is lost.
    static func removeAudio(_ input: URL, output: URL) async throws {
        let asset = AVURLAsset(url: input)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw FileToolError.noAudio }
        let composition = AVMutableComposition()
        let duration = try await asset.load(.duration)
        for track in try await asset.loadTracks(withMediaType: .video) {
            guard let copy = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            try copy.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: track, at: .zero)
            copy.preferredTransform = try await track.load(.preferredTransform)
        }
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        try await export(session, to: output, as: output.pathExtension.lowercased() == "mov" ? .mov : .mp4)
    }

    // MARK: Trim

    /// The part of a video to keep, as typed: "0:10-0:45", "1:02:03-1:05:00", "10-45" (seconds), "-0:30" (the first 30
    /// seconds), "1:00-" (from a minute to the end), with or without "kırp"/"trim" before it. Spaces don't matter.
    /// "." works like ":" because Turkish writes 14.30 for a time, so "1.30" is a minute and a half; that leaves no
    /// fractions of a second, which a cut that keeps the picture as it is couldn't hit anyway.
    struct TrimRange: Equatable, Sendable {
        /// nil: from the start.
        var start: Double?
        /// nil: to the end.
        var end: Double?

        /// nil when the text isn't a part of a video. An end before the start still parses, so the row can say why
        /// it won't work instead of disappearing.
        static func parse(_ text: String) -> TrimRange? {
            var text = Fuzzy.fold(text.trimmingCharacters(in: .whitespaces))
                .replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-")
            let words = text.split(separator: " ", maxSplits: 1).map(String.init)
            if words.count == 2, ["kirp", "kes", "trim", "cut"].contains(words[0]) { text = words[1] }
            text.removeAll { $0 == " " }
            let sides = text.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            guard sides.count == 2, !(sides[0].isEmpty && sides[1].isEmpty) else { return nil }
            var range = TrimRange()
            if !sides[0].isEmpty {
                guard let start = seconds(sides[0]) else { return nil }
                range.start = start
            }
            if !sides[1].isEmpty {
                guard let end = seconds(sides[1]) else { return nil }
                range.end = end
            }
            return range
        }

        /// "45", "0:45", "1:02:03", "1.30" → seconds. Minutes and seconds after the first number take two digits
        /// and stay under 60, like on a clock.
        static func seconds(_ token: String) -> Double? {
            let parts = token.split(separator: /[:.]/, omittingEmptySubsequences: false)
            guard (1...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
                  parts[0].count <= 6 else { return nil }
            var total = 0
            for (index, part) in parts.enumerated() {
                guard let value = Int(part) else { return nil }
                if index > 0 { guard part.count == 2, value < 60 else { return nil } }
                total = total * 60 + value
            }
            return Double(total)
        }

        var isEmpty: Bool {
            guard let start, let end else { return false }
            return end <= start
        }

        /// Where the cut starts and ends in a video this long. An end past the video stops at its end.
        func bounds(duration: Double) throws -> (start: Double, end: Double) {
            guard !isEmpty else { throw FileToolError.trimEmpty }
            let start = start ?? 0
            guard start < duration - 0.05 else { throw FileToolError.trimOutside(TrimRange.clock(duration)) }
            let end = min(end ?? duration, duration)
            guard end - start >= 0.1 else { throw FileToolError.trimEmpty }
            guard start > 0.05 || end < duration - 0.05 else { throw FileToolError.trimWhole }
            return (start, end)
        }

        /// "0:10 – 0:45", "1:00 – the end".
        var label: String {
            "\(TrimRange.clock(start ?? 0)) – \(end.map(TrimRange.clock) ?? L("sonu", "the end"))"
        }

        /// "0:45", "1:02:03".
        static func clock(_ seconds: Double) -> String {
            let total = Int(seconds.rounded())
            let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
            return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
        }

        /// For the new file's name, "0.10-0.45": a ":" shows as "/" in Finder.
        static func fileNote(start: Double, end: Double) -> String {
            "\(clock(start))-\(clock(end))".replacingOccurrences(of: ":", with: ".")
        }
    }

    /// MOV stays MOV and MP4 stays MP4; anything else becomes MOV, which takes every kind of picture as it is.
    static func trimmedExtension(for input: URL) -> String {
        let ext = input.pathExtension.lowercased()
        return ["mov", "mp4", "m4v"].contains(ext) ? ext : "mov"
    }

    /// Keeps `start`…`end` seconds of the video. The picture and sound are copied as they are (no quality lost,
    /// seconds even for a long film), with the way it's turned and its details (date, place); only a video that
    /// can't be copied that way is written again.
    static func trim(_ input: URL, from start: Double, to end: Double, output: URL,
                     progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let asset = AVURLAsset(url: input)
        guard try await !asset.loadTracks(withMediaType: .video).isEmpty else { throw FileToolError.noVideo }
        let type: AVFileType = switch output.pathExtension.lowercased() {
        case "mov": .mov
        case "m4v": .m4v
        default: .mp4
        }
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
        let metadata = try await asset.load(.metadata)
        var failure: Error?
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality] {
            guard await AVAssetExportSession.compatibility(ofExportPreset: preset, with: asset, outputFileType: type),
                  let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            session.timeRange = range
            session.metadata = metadata
            do {
                try await export(session, to: output, as: type, progress: progress)
                return
            } catch {
                failure = error
            }
        }
        throw failure ?? FileToolError.cantWrite(output.lastPathComponent)
    }

    private static func export(_ session: AVAssetExportSession, to output: URL, as type: AVFileType,
                               progress: (@Sendable (Double) -> Void)? = nil) async throws {
        try? FileManager.default.removeItem(at: output)
        session.outputURL = output
        session.outputFileType = type
        let box = Box(session)
        // The session only tells how far it got when asked.
        let watcher = progress.map { report in
            Task.detached {
                while !Task.isCancelled {
                    report(Double(box.value.progress))
                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
            }
        }
        defer { watcher?.cancel() }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            box.value.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: output)
            throw session.error ?? FileToolError.cantWrite(output.lastPathComponent)
        }
    }
}
