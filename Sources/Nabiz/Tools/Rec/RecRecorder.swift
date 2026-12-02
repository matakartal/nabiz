// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import AVFoundation
import ScreenCaptureKit

/// Writes ScreenCaptureKit's samples into a .mov: HEVC video (fine for 5K and Retina), system sound and the
/// microphone as separate AAC tracks. Lives on its own queue; the main actor only starts and stops it.
final class RecWriter: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "nabiz.rec.writer", qos: .userInteractive)
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let sound: AVAssetWriterInput?
    private let microphone: AVAssetWriterInput?
    private let lock = NSLock()
    private var started = false
    private var first = CMTime.invalid
    private var frames = 0
    private var dropped = 0
    /// While paused nothing is written; on resume every later sample is moved back by the time spent paused, so the
    /// file plays straight through. Both are host-clock times, the clock ScreenCaptureKit stamps samples with.
    private var paused = false
    private var offset = CMTime.zero
    private var resumedAt = CMTime.invalid
    private var reported = false
    /// Called (on the writer's queue) once when the recording can't go on: ScreenCaptureKit stopped (display asleep,
    /// permission gone, "Stop sharing") or the file can't be written (disk full).
    var onStop: (@Sendable (Error?) -> Void)?

    init(url: URL, width: Int, height: Int, fps: Int, sound wantsSound: Bool, microphone wantsMicrophone: Bool) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Written in pieces, so a crash, a full disk or a quit still leaves a playable file up to the last piece.
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        let bitrate = min(Double(width * height * fps) * 0.09, 120_000_000)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps,
                AVVideoAllowFrameReorderingKey: false,
            ] as [String: Any],
            // Tagged the way the frames come in, so colours match the screen everywhere the file is played.
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        video.expectsMediaDataInRealTime = true
        writer.add(video)
        func audioInput(channels: Int) -> AVAssetWriterInput {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: channels,
                AVEncoderBitRateKey: channels == 1 ? 96_000 : 160_000,
            ])
            input.expectsMediaDataInRealTime = true
            return input
        }
        sound = wantsSound ? audioInput(channels: 2) : nil
        microphone = wantsMicrophone ? audioInput(channels: 1) : nil
        if let sound { writer.add(sound) }
        if let microphone { writer.add(microphone) }
        super.init()
    }

    /// The first frame's time on the host clock, which the pointer samples are measured against.
    var firstFrameSeconds: Double? {
        lock.lock(); defer { lock.unlock() }
        return first.isValid ? first.seconds : nil
    }

    var frameCount: Int {
        lock.lock(); defer { lock.unlock() }
        return frames
    }

    /// Frames the encoder couldn't take in time (a sign the recording will look choppy).
    var droppedCount: Int {
        lock.lock(); defer { lock.unlock() }
        return dropped
    }

    /// Why writing stopped, when it did (a full disk, an encoder error).
    var failure: Error? { writer.status == .failed ? writer.error : nil }

    func pause() {
        queue.async { [self] in paused = true }
    }

    /// `pausedFor` is how long the pause lasted on the host clock, the same span the pointer track leaves out.
    func resume(at time: CMTime, pausedFor: CMTime) {
        queue.async { [self] in
            guard paused else { return }
            offset = CMTimeAdd(offset, pausedFor)
            resumedAt = time
            paused = false
        }
    }

    private func report(_ error: Error?) {
        let first: Bool = lock.withLock {
            defer { reported = true }
            return !reported
        }
        if first { onStop?(error) }
    }

    /// The sample moved back by the time spent paused (the same buffer when there was no pause).
    private func shifted(_ buffer: CMSampleBuffer) -> CMSampleBuffer? {
        guard offset != .zero else { return buffer }
        var count: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        var timing = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: max(count, 1))
        guard CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: timing.count, arrayToFill: &timing, entriesNeededOut: &count) == noErr
        else { return nil }
        for index in timing.indices {
            if timing[index].presentationTimeStamp.isValid { timing[index].presentationTimeStamp = CMTimeSubtract(timing[index].presentationTimeStamp, offset) }
            if timing[index].decodeTimeStamp.isValid { timing[index].decodeTimeStamp = CMTimeSubtract(timing[index].decodeTimeStamp, offset) }
        }
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: timing.count,
                                              sampleTimingArray: &timing, sampleBufferOut: &copy)
        return copy
    }

    /// False for samples that fall in a pause (or arrive late from before the last resume).
    private func keeps(_ buffer: CMSampleBuffer) -> Bool {
        !paused && (!resumedAt.isValid || buffer.presentationTimeStamp >= resumedAt)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard buffer.isValid, !lock.withLock({ reported }) else { return }
        switch type {
        case .screen:
            // Only complete frames carry pixels; idle ones just say "nothing changed".
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete, keeps(buffer) else { return }
            let time = buffer.presentationTimeStamp
            if !started {
                guard writer.startWriting() else { report(writer.error); return }
                writer.startSession(atSourceTime: time)
                lock.lock(); started = true; first = time; lock.unlock()
            }
            if video.isReadyForMoreMediaData, let sample = shifted(buffer), video.append(sample) {
                lock.lock(); frames += 1; lock.unlock()
            } else {
                lock.lock(); dropped += 1; lock.unlock()
                // A failed writer takes nothing more: stop now, so what was written up to here is kept.
                if writer.status == .failed { report(writer.error) }
            }
        case .audio:
            if started, keeps(buffer), let sound, sound.isReadyForMoreMediaData, let sample = shifted(buffer) { sound.append(sample) }
        default:
            if #available(macOS 15.0, *), type == .microphone, started, keeps(buffer), let microphone, microphone.isReadyForMoreMediaData,
               let sample = shifted(buffer) {
                microphone.append(sample)
            }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        report(error)
    }

    /// Ends the file at `end` (host time), so the last still frame lasts until the moment Stop was pressed.
    /// False when nothing was written or the writer had failed; the pieces written before a failure stay on disk.
    func finish(at end: CMTime) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard started, writer.status == .writing else {
                    if writer.status == .unknown { writer.cancelWriting() }
                    continuation.resume(returning: false)
                    return
                }
                video.markAsFinished()
                sound?.markAsFinished()
                microphone?.markAsFinished()
                writer.endSession(atSourceTime: CMTimeMaximum(CMTimeSubtract(end, offset), first))
                writer.finishWriting { [self] in
                    continuation.resume(returning: self.writer.status == .completed)
                }
            }
        }
    }
}

/// Pauses during a recording, on the host clock: the pointer track leaves them out the same way the video does.
enum RecPauses {
    /// `time` (host seconds) on the recording's own clock, or nil when it falls inside a pause.
    static func shift(_ time: Double, first: Double, pauses: [(start: Double, end: Double)]) -> Double? {
        var skipped = 0.0
        for pause in pauses {
            if time >= pause.end { skipped += pause.end - pause.start }
            else if time >= pause.start { return nil }
        }
        return time - first - skipped
    }

    /// How long the pauses that ended before `time` lasted.
    static func total(_ pauses: [(start: Double, end: Double)]) -> Double {
        pauses.reduce(0) { $0 + max(0, $1.end - $1.start) }
    }
}

/// Records the screen (or part of it) with the pointer kept out of the picture: its path, clicks and shape are
/// written down instead, so the editor can draw it smooth and large and zoom where you click.
@MainActor
final class RecRecorder {
    static let shared = RecRecorder()

    private(set) var isRecording = false
    /// Starting or still saving: a second start now would share (and overwrite) this recording's id and tracks.
    private(set) var busy = false
    private(set) var startedAt: Date?
    /// Since when it's paused (host seconds), nil while recording.
    private(set) var pausedSince: Double?
    /// Said once after a stop that didn't go as planned (a full disk, a lost display): why, and what was kept.
    private(set) var stopNote: String?
    var onChange: () -> Void = {}

    private var stream: SCStream?
    private var writer: RecWriter?
    private var id = UUID()
    private var screen: NSScreen?
    private var displayID: CGDirectDisplayID = 0
    private var area = CGRect.zero
    private var scale: CGFloat = 2
    private var size = CGSize.zero
    /// Recording one window (its corners are transparent).
    private var isWindow = false
    private var windowID: CGWindowID?
    /// The recorded window's frame now, in global top-left points: it can move and resize while recording.
    private var windowFrame = CGRect.zero
    private var lastWindowCheck = 0.0
    private var timer: Timer?
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    /// Pointer samples and clicks in host-clock seconds, converted when the recording ends.
    private var moves: [RecTrack.Point] = []
    private var clicks: [RecTrack.Point] = []
    private var shapes: [RecTrack.Shape] = []
    private var cursors: [RecCursor] = []
    private var cursorKeys: [String] = []
    private var lastShapeCheck = 0.0
    private var activity: NSObjectProtocol?
    private var camera: RecCamera?
    private var keys: [RecTrack.Key] = []
    private var typing: [Double] = []
    private var typingKinds: [Int] = []
    private var carets: [RecTrack.Point] = []
    private var lastCaretCheck = 0.0
    /// The focused field is a password field: no keys, not even when they were typed, are written down.
    private var secureField = false
    private var pauses: [(start: Double, end: Double)] = []
    /// Paused because the screen locked, so unlocking carries on by itself.
    private var pausedByLock = false
    private var lastDraft = 0.0
    private var lastDiskCheck = 0.0
    private var hostStart = 0.0

    private static var hostNow: Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// How long it has recorded, leaving out pauses.
    var elapsed: Double {
        guard isRecording else { return 0 }
        let now = pausedSince ?? Self.hostNow
        return max(0, now - hostStart - RecPauses.total(pauses))
    }

    /// Free space where recordings go, in bytes (nil when macOS won't say).
    static func freeSpace() -> Int64? {
        let values = try? RecStore.folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    /// Starts recording `rect` (points, top-left origin, on `screen`); nil records the whole screen.
    /// With `window`, only that window is recorded (even when something covers it); `rect` is then its frame.
    /// With `wholeApp` too, every window of that window's app on the screen is recorded instead.
    func start(screen: NSScreen, rect: CGRect?, window windowID: CGWindowID? = nil, wholeApp: Bool = false, sound: Bool, microphone: Bool,
               camera wantsCamera: Bool = false) async throws {
        guard !isRecording, !busy else { throw RecError.busy }
        busy = true
        defer { busy = false }
        // Five minutes of a 5K screen is about a gigabyte: refuse to start where it would fill the disk at once.
        if let free = Self.freeSpace(), free < 1_000_000_000 { throw RecError.lowDisk }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let display = content.displays.first(where: { $0.displayID == number }) else { throw RecError.noDisplay }
        let picked = windowID.flatMap { id in content.windows.first { $0.windowID == id } }
        // Nabız itself is never recorded whole: its recording bar and camera would be in the picture.
        let app = wholeApp ? picked?.owningApplication.flatMap { $0.processID == ProcessInfo.processInfo.processIdentifier ? nil : $0 } : nil
        // Password managers, the apps kept out of the clipboard and notification banners stay out of the picture,
        // unless that very window was picked.
        let hidden = ScreenPrivacy.excludedApps(in: content, hidePrivate: Prefs.bool(Prefs.recHidePrivate))
        let filter: SCContentFilter = if let app {
            SCContentFilter(display: display, including: [app], exceptingWindows: [])
        } else if let picked {
            SCContentFilter(desktopIndependentWindow: picked)
        } else {
            SCContentFilter(display: display, excludingApplications: hidden, exceptingWindows: [])
        }
        let single = picked != nil && app == nil

        let full = CGRect(origin: .zero, size: screen.frame.size)
        // A window keeps its whole size, even where it runs off the screen; a whole app takes the whole screen.
        let area = single ? (rect ?? full).integral : app != nil ? full : (rect ?? full).intersection(full).integral
        let scale = screen.backingScaleFactor
        // Even sizes: HEVC wants them.
        let width = Int(area.width * scale) / 2 * 2, height = Int(area.height * scale) / 2 * 2
        guard width > 16, height > 16 else { throw RecError.tooSmall }

        let config = SCStreamConfiguration()
        config.width = width
        config.height = height
        if single {
            config.ignoreShadowsSingleWindow = true
            config.scalesToFit = true
        } else if area != full {
            config.sourceRect = area
        }
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        // 4:2:0 straight into the encoder: half the memory traffic of BGRA, so even a 5K screen keeps its 60 frames.
        config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        config.colorSpaceName = CGColorSpace.sRGB
        config.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        config.showsCursor = false
        config.queueDepth = 8
        config.capturesAudio = sound
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        if #available(macOS 15.0, *) {
            config.captureMicrophone = microphone
            let chosen = Prefs.string(Prefs.recMicrophone)
            if microphone, !chosen.isEmpty, AVCaptureDevice(uniqueID: chosen) != nil { config.microphoneCaptureDeviceID = chosen }
        }

        let id = UUID()
        try FileManager.default.createDirectory(at: RecStore.folder(for: id), withIntermediateDirectories: true)
        let micOn: Bool = if #available(macOS 15.0, *) { microphone } else { false }
        let writer: RecWriter
        let stream: SCStream
        do {
            writer = try RecWriter(url: RecStore.video(for: id), width: width, height: height, fps: 60, sound: sound, microphone: micOn)
            // macOS's own "Stop sharing", a sleeping display, a lost permission or a full disk ends it like the stop
            // button, keeping what was recorded.
            writer.onStop = { error in Task { @MainActor in RecControl.stop(because: error) } }
            stream = SCStream(filter: filter, configuration: config, delegate: writer)
            try stream.addStreamOutput(writer, type: .screen, sampleHandlerQueue: writer.queue)
            if sound { try stream.addStreamOutput(writer, type: .audio, sampleHandlerQueue: writer.queue) }
            if #available(macOS 15.0, *), micOn { try stream.addStreamOutput(writer, type: .microphone, sampleHandlerQueue: writer.queue) }
            try await stream.startCapture()
        } catch {
            // Nothing was recorded: no empty folder is left behind.
            RecStore.delete(id)
            throw error
        }

        self.id = id
        self.screen = screen
        self.displayID = number
        self.area = area
        self.scale = scale
        self.size = CGSize(width: width, height: height)
        self.isWindow = single
        self.windowID = single ? windowID : nil
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        windowFrame = CGRect(x: screen.frame.minX + area.minX, y: mainHeight - screen.frame.maxY + area.minY, width: area.width, height: area.height)
        moves = []; clicks = []; shapes = []; cursors = []; cursorKeys = []; keys = []; typing = []; typingKinds = []; carets = []
        lastCaretCheck = 0; secureField = false; pauses = []; pausedSince = nil; pausedByLock = false; stopNote = nil
        lastDraft = Self.hostNow; lastDiskCheck = lastDraft; lastWindowCheck = 0; hostStart = lastDraft
        if wantsCamera {
            let camera = RecCamera()
            do {
                try camera.start(to: RecStore.folder(for: id).appendingPathComponent("camera.mov"))
                self.camera = camera
            } catch {
                ShotLog.write("camera failed: \(error)")
                Monitor.panelActions.flash(L("Kamera açılamadı; kayıt kamerasız sürüyor", "The camera didn't start; recording without it"))
            }
        }
        self.stream = stream
        self.writer = writer
        isRecording = true
        startedAt = Date()
        startTracking()
        watch()
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled],
                                                         reason: "Screen recording")
        onChange()
    }

    // MARK: Pause

    var isPaused: Bool { pausedSince != nil }

    func pause() {
        guard isRecording, pausedSince == nil else { return }
        pausedSince = Self.hostNow
        writer?.pause()
        camera?.pause()
        onChange()
    }

    func resume() {
        guard isRecording, let since = pausedSince else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        pauses.append((since, now.seconds))
        pausedSince = nil
        pausedByLock = false
        let span = CMTime(seconds: now.seconds - since, preferredTimescale: 1_000_000_000)
        writer?.resume(at: now, pausedFor: span)
        camera?.resume(pausedFor: span)
        onChange()
    }

    // MARK: Stop

    /// Stops and saves; returns the recording, or nil if nothing was captured. When the writer failed half way
    /// (a full disk), what was written before is kept and `stopNote` says so.
    func stop(because reason: Error? = nil) async -> RecMeta? {
        guard isRecording, let stream, let writer else { return nil }
        isRecording = false
        busy = true
        defer { busy = false }
        stopTracking()
        unwatch()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        // Stopped while paused: the file ends where the pause began.
        let end = pausedSince.map { CMTime(seconds: $0, preferredTimescale: 1_000_000_000) } ?? CMClockGetTime(CMClockGetHostTimeClock())
        pausedSince = nil
        try? await stream.stopCapture()
        self.stream = nil
        self.writer = nil
        let cameraStart = await camera?.stop()
        camera = nil
        let ok = await writer.finish(at: end)
        defer { onChange() }
        let problem = writer.failure ?? reason
        guard let first = writer.firstFrameSeconds, writer.frameCount > 0 else {
            RecStore.delete(id)
            stopNote = problem.map { RecControl.describe($0) }
            return nil
        }
        var meta = makeMeta(first: first, end: end.seconds, cameraStart: cameraStart)
        if !ok {
            // The file wasn't closed, but every 5-second piece before the failure plays: keep those.
            guard let kept = await RecStore.playableDuration(RecStore.video(for: id)), kept > 0.3 else {
                RecStore.delete(id)
                stopNote = problem.map { RecControl.describe($0) } ?? L("Kayıt kaydedilemedi", "The recording couldn't be saved")
                return nil
            }
            meta.duration = min(meta.duration, kept)
            stopNote = L("Kayıt yarıda kesildi (\(problem.map { RecControl.describe($0) } ?? L("dosya yazılamadı", "the file couldn't be written"))). İlk \(RecFormat.duration(kept)) kurtarıldı.",
                         "The recording stopped early (\(problem.map { RecControl.describe($0) } ?? L("dosya yazılamadı", "the file couldn't be written"))). The first \(RecFormat.duration(kept)) were kept.")
        } else if let problem {
            stopNote = L("Kayıt durdu: \(RecControl.describe(problem))", "Recording stopped: \(RecControl.describe(problem))")
        } else if writer.droppedCount > max(30, writer.frameCount / 20) {
            stopNote = L("Mac yetişemedi, \(writer.droppedCount) kare atlandı; video yer yer takılabilir.",
                         "The Mac couldn't keep up and skipped \(writer.droppedCount) frames; the video may stutter in places.")
        }
        let seconds = max(0.1, meta.duration)
        ShotLog.write(String(format: "recorded %.1f s, %d×%d, %d frames (%.0f fps while moving), %d dropped",
                             seconds, Int(size.width), Int(size.height), writer.frameCount, Double(writer.frameCount) / seconds, writer.droppedCount))
        if meta.edit.style.autoZoom {
            meta.edit.zooms = RecZoomPlanner.plan(clicks: meta.track.clicks, carets: meta.track.carets, size: size, duration: meta.duration)
            meta.edit.zoomsMade = true
        }
        RecStore.save(meta)
        RecStore.removeDraft(id)
        return meta
    }

    /// Stops and throws the recording away (for "discard" and "record again").
    func discard() async {
        let id = id
        _ = await stop()
        RecStore.delete(id)
        stopNote = nil
    }

    /// Everything noticed so far as a recording ending at `end` (host seconds), with times moved onto the video's
    /// clock (pauses left out).
    private func makeMeta(first: Double, end: Double, cameraStart: Double?) -> RecMeta {
        let pauses = pauses
        let shift = { (point: RecTrack.Point) -> RecTrack.Point? in
            RecPauses.shift(point.t, first: first, pauses: pauses).map { RecTrack.Point(t: max(0, $0), x: point.x, y: point.y) }
        }
        var track = RecTrack(moves: moves.compactMap(shift), clicks: clicks.compactMap(shift).filter { $0.t > 0 })
        track.shapes = shapes.compactMap { shape in RecPauses.shift(shape.t, first: first, pauses: pauses).map { RecTrack.Shape(t: max(0, $0), index: shape.index) } }
        track.keys = keys.compactMap { key in RecPauses.shift(key.t, first: first, pauses: pauses).map { RecTrack.Key(t: $0, text: key.text) } }.filter { $0.t >= 0 }
        let typed = zip(typing, typingKinds).compactMap { t, kind in RecPauses.shift(t, first: first, pauses: pauses).map { ($0, kind) } }.filter { $0.0 >= 0 }
        track.typing = typed.map(\.0)
        track.typingKinds = typed.map(\.1)
        track.carets = carets.compactMap { point in RecPauses.shift(point.t, first: first, pauses: pauses).map { RecTrack.Point(t: $0, x: point.x, y: point.y) } }
            .filter { $0.t >= 0 }
        let duration = max(0.1, end - first - RecPauses.total(pauses))
        var meta = RecMeta(id: id, created: startedAt ?? Date(), duration: duration, width: Int(size.width), height: Int(size.height),
                           scale: scale, track: track, edit: RecEdit(), cursors: cursors)
        meta.cameraOffset = cameraStart.map { $0 - first }
        // macOS window corners are about 16 pt; a little more covers the antialiased edge.
        if isWindow { meta.windowCorner = 17 * scale }
        return meta
    }

    /// Every 10 seconds what has been noticed is written next to the video, so a crash or a forced quit still
    /// leaves a recording the next launch can put back in the list.
    private func saveDraft(now: Double) {
        guard let first = writer?.firstFrameSeconds else { return }
        let meta = makeMeta(first: first, end: now, cameraStart: camera?.firstFrameSeconds)
        Task.detached(priority: .utility) { RecStore.saveDraft(meta) }
    }

    // MARK: Sleep, lock, displays

    private func watch() {
        let workspace = NSWorkspace.shared.notificationCenter
        let add = { (center: NotificationCenter, name: Notification.Name, action: @escaping @MainActor () -> Void) in
            let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { action() } }
            self.observers.append((center, token))
        }
        // Going to sleep ends the recording; what was recorded is kept.
        add(workspace, NSWorkspace.willSleepNotification) {
            RecControl.stop(because: RecError.sleep)
        }
        // The lock screen is never recorded: locking pauses, unlocking carries on.
        add(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) {
            guard RecRecorder.shared.isRecording, !RecRecorder.shared.isPaused else { return }
            RecRecorder.shared.pause()
            RecRecorder.shared.pausedByLock = true
        }
        add(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) {
            if RecRecorder.shared.pausedByLock { RecRecorder.shared.resume() }
        }
        // A display unplugged ends its recording; one that only moved or changed resolution keeps going.
        add(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) {
            RecRecorder.shared.screensChanged()
        }
    }

    private func unwatch() {
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
    }

    private func screensChanged() {
        guard isRecording else { return }
        let found = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == displayID }
        guard let found else { RecControl.stop(because: RecError.displayGone); return }
        screen = found
    }

    /// Disk space, the longest length and the recorded window, checked a few times a minute.
    private func checkLimits(now: Double) {
        if now - lastDraft > 10 {
            lastDraft = now
            saveDraft(now: now)
        }
        if now - lastDiskCheck > 5 {
            lastDiskCheck = now
            if let free = Self.freeSpace(), free < 300_000_000 { RecControl.stop(because: RecError.lowDisk); return }
            let limit = Prefs.int(Prefs.recMaxMinutes)
            if limit > 0, elapsed >= Double(limit * 60) { RecControl.stop(because: RecError.maxLength(limit)); return }
        }
        if let windowID, now - lastWindowCheck > 0.2 {
            lastWindowCheck = now
            guard let frame = Self.frame(of: windowID) else { RecControl.stop(because: RecError.windowClosed); return }
            windowFrame = frame
        }
    }

    /// A window's frame in global top-left points, nil once it's closed.
    private static func frame(of id: CGWindowID) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
              let info = list.first, let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return rect
    }

    // MARK: Pointer

    private func startTracking() {
        lastShapeCheck = 0
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
            MainActor.assumeIsolated { RecRecorder.shared.sample() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let click: (NSEvent) -> Void = { _ in MainActor.assumeIsolated { RecRecorder.shared.click() } }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: click) { monitors.append(global) }
        // Keys reach a global monitor only with Accessibility access (Nabız asks for it for pasting).
        let key: (NSEvent) -> Void = { event in
            let code = Int(event.keyCode), flags = event.modifierFlags, characters = event.charactersIgnoringModifiers, repeated = event.isARepeat
            MainActor.assumeIsolated { RecRecorder.shared.key(code, flags, characters, repeated: repeated) }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: key) { monitors.append(global) }
        // A global monitor never sees Nabız's own windows (Settings, the panel): those come through a local one.
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { event in click(event); return event }) {
            monitors.append(local)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in key(event); return event }) { monitors.append(local) }
        sample()
    }

    private func stopTracking() {
        timer?.invalidate()
        timer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    /// A point in global top-left coordinates (Accessibility's and the window list's) in the video's pixels.
    private func videoPoint(globalTopLeft point: CGPoint) -> (Double, Double)? {
        guard let screen else { return nil }
        if isWindow {
            // The window is scaled to fit the video, keeping its shape, and centred.
            let fit = min(size.width / max(windowFrame.width, 1), size.height / max(windowFrame.height, 1))
            let dx = (size.width - windowFrame.width * fit) / 2, dy = (size.height - windowFrame.height * fit) / 2
            return (Double((point.x - windowFrame.minX) * fit + dx), Double((point.y - windowFrame.minY) * fit + dy))
        }
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let screenTop = mainHeight - screen.frame.maxY
        return (Double((point.x - screen.frame.minX - area.minX) * scale), Double((point.y - screenTop - area.minY) * scale))
    }

    /// The pointer in the recorded area's pixels, top-left origin; nil while it's on another display.
    private func pointer() -> (Double, Double)? {
        guard let screen else { return nil }
        let global = NSEvent.mouseLocation
        if !isWindow, !screen.frame.insetBy(dx: -1, dy: -1).contains(global) { return nil }
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        return videoPoint(globalTopLeft: CGPoint(x: global.x, y: mainHeight - global.y))
    }

    private func sample() {
        guard isRecording else { return }
        let now = Self.hostNow
        checkLimits(now: now)
        guard isRecording, pausedSince == nil, let (x, y) = pointer() else { return }
        if let last = moves.last, abs(last.x - x) < 0.25, abs(last.y - y) < 0.25 {
            // Still: no new sample, but keep checking the shape now and then.
        } else {
            moves.append(RecTrack.Point(t: now, x: x, y: y))
        }
        if now - lastShapeCheck > 0.1 {
            lastShapeCheck = now
            recordShape(at: now)
        }
    }

    /// Shortcuts are written down as they look (⌘⇧4); ordinary typing only as a moment, never as letters, and in a
    /// password field nothing at all.
    private func key(_ code: Int, _ flags: NSEvent.ModifierFlags, _ characters: String?, repeated: Bool) {
        guard isRecording, pausedSince == nil, !repeated else { return }
        let now = Self.hostNow
        // Where the text goes, and whether it's a password field, a few times a second at most.
        var spot: (x: Double, y: Double)?
        if now - lastCaretCheck > 0.12 {
            lastCaretCheck = now
            (spot, secureField) = caret()
        }
        guard !secureField else { return }
        // ⌥ alone types characters (ş, é, @ on some layouts), so only ⌘ and ⌃ make a shortcut.
        let held = flags.intersection([.command, .control])
        let special: [Int: String] = [36: "↩", 76: "↩", 53: "⎋", 48: "⇥", 123: "←", 124: "→", 125: "↓", 126: "↑"]
        if !held.isEmpty {
            let (_, symbols) = HotKey.modifiers(flags)
            keys.append(RecTrack.Key(t: now, text: symbols + HotKey.keyName(code, characters)))
        } else if let name = special[code] {
            keys.append(RecTrack.Key(t: now, text: name))
        } else {
            typing.append(now)
            typingKinds.append(RecClickSound.kind(forKeyCode: code))
            if let spot { carets.append(RecTrack.Point(t: now, x: spot.x, y: spot.y)) }
        }
    }

    private static func sharp(_ image: NSImage) -> NSBitmapImageRep? {
        let width = Int(image.size.width * 4), height = Int(image.size.height * 4)
        guard width > 0, height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// The text cursor's centre in the recorded area's pixels, from Accessibility: the caret's own bounds when the
    /// app reports them, else the middle of the focused text field. Never what is typed.
    private func caret() -> ((x: Double, y: Double)?, secure: Bool) {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return (nil, false) }
        let element = focused as! AXUIElement
        var subrole: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) == .success,
           (subrole as? String) == (kAXSecureTextFieldSubrole as String) {
            return (nil, true)
        }
        var rect = CGRect.null
        var range: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range {
            var bounds: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
               let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() {
                AXValueGetValue(bounds as! AXValue, .cgRect, &rect)
            }
        }
        if rect.isNull || rect.width > 2000 || (rect.width == 0 && rect.height == 0) {
            var position: CFTypeRef?, size: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
               AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
               let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() {
                var origin = CGPoint.zero, extent = CGSize.zero
                AXValueGetValue(position as! AXValue, .cgPoint, &origin)
                AXValueGetValue(size as! AXValue, .cgSize, &extent)
                rect = CGRect(origin: origin, size: extent)
            }
        }
        guard !rect.isNull, rect.width < 4000,
              // Accessibility uses global top-left coordinates.
              let (x, y) = videoPoint(globalTopLeft: CGPoint(x: rect.midX, y: rect.midY)),
              x >= 0, y >= 0, x <= size.width, y <= size.height else { return (nil, false) }
        return ((x, y), false)
    }

    private func click() {
        guard isRecording, pausedSince == nil, let (x, y) = pointer() else { return }
        clicks.append(RecTrack.Point(t: Self.hostNow, x: x, y: y))
    }

    /// The pointer's look (arrow, I-beam, hand…), saved once per kind and noted when it changes.
    private func recordShape(at time: Double) {
        guard let cursor = NSCursor.currentSystem else { return }
        let image = cursor.image
        guard let tiff = image.tiffRepresentation else { return }
        let key = "\(image.size.width)x\(image.size.height)@\(cursor.hotSpot.x),\(cursor.hotSpot.y)#\(tiff.hashValue)"
        let index: Int
        if let found = cursorKeys.firstIndex(of: key) {
            index = found
        } else {
            index = cursors.count
            let file = "cursor-\(index).png"
            // Drawn at 4× from the cursor's best representation, so it stays sharp when shown large and zoomed.
            if let png = Self.sharp(image)?.representation(using: .png, properties: [:]) {
                try? png.write(to: RecStore.folder(for: id).appendingPathComponent(file))
            }
            cursorKeys.append(key)
            cursors.append(RecCursor(file: file, width: image.size.width, height: image.size.height,
                                     hotX: cursor.hotSpot.x, hotY: cursor.hotSpot.y))
        }
        if shapes.last?.index != index { shapes.append(RecTrack.Shape(t: time, index: index)) }
    }
}

enum RecError: LocalizedError, Equatable {
    case noDisplay, tooSmall, noCamera, busy, noMicrophoneAccess, lowDisk, sleep, displayGone, windowClosed, cancelled
    case maxLength(Int)

    var errorDescription: String? {
        switch self {
        case .lowDisk: L("diskte yer kalmadı", "the disk is almost full")
        case .sleep: L("Mac uykuya geçti", "the Mac went to sleep")
        case .displayGone: L("ekran çıkarıldı", "the display was unplugged")
        case .windowClosed: L("pencere kapandı", "the window was closed")
        case .cancelled: L("vazgeçildi", "cancelled")
        case .maxLength(let minutes): L("en uzun süreye (\(minutes) dk) ulaşıldı", "it reached the longest length (\(minutes) min)")
        case .noMicrophoneAccess: L("Nabız'ın mikrofon izni yok. Gizlilik ve Güvenlik → Mikrofon'da Nabız'ı aç ya da mikrofonu kapatıp kaydet.",
                                    "Nabız isn't allowed to use the microphone. Turn Nabız on in Privacy & Security → Microphone, or record with the microphone off.")
        case .noDisplay: L("Ekran bulunamadı", "Couldn't find the display")
        case .tooSmall: L("Alan çok küçük", "The area is too small")
        case .noCamera: L("Kamera bulunamadı", "No camera found")
        case .busy: L("Zaten kayıt yapılıyor", "Already recording")
        }
    }
}
