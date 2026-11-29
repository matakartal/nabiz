// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import AVFoundation

/// The camera during a recording: its own file (camera.mov, H.264), with the time of its first frame on the host
/// clock so the editor can line it up with the screen, and a small live bubble so you can see yourself (Nabız's own
/// windows stay out of the screen recording, so the bubble isn't recorded twice).
final class RecCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "nabiz.rec.camera")
    /// Starting and stopping the session block; they get their own queue, apart from the frames'.
    private let sessionQueue = DispatchQueue(label: "nabiz.rec.camera.session")
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var first: CMTime = .invalid
    private let lock = NSLock()
    private var preview: NSPanel?
    /// Pauses work like the screen's: nothing is written, and later frames are moved back by the time paused.
    private var paused = false
    private var offset = CMTime.zero
    private var disconnect: NSObjectProtocol?

    /// The camera chosen in Settings, or the Mac's default one.
    static var device: AVCaptureDevice? {
        let chosen = Prefs.string(Prefs.recCamera)
        return (chosen.isEmpty ? nil : AVCaptureDevice(uniqueID: chosen)) ?? AVCaptureDevice.default(for: .video)
    }

    /// Cameras to pick from in Settings, with the built-in one first.
    static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera, .deskViewCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    var firstFrameSeconds: Double? {
        let start = lock.withLock { first }
        return start.isValid ? start.seconds : nil
    }

    func pause() { queue.async { [self] in paused = true } }

    func resume(pausedFor span: CMTime) {
        queue.async { [self] in
            guard paused else { return }
            offset = CMTimeAdd(offset, span)
            paused = false
        }
    }

    /// Asks for the camera if macOS hasn't been told yet. False when it's refused or there is none.
    static func allowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return device != nil
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    func start(to url: URL) throws {
        guard let device = Self.device else { throw RecError.noCamera }
        let deviceInput = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        // 720p where the camera has it; otherwise its own best size, kept in its own shape below.
        session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
        if session.canAddInput(deviceInput) { session.addInput(deviceInput) }
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()

        let native = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let fit = min(1, 1280 / max(Double(native.width), 1))
        let width = native.width > 0 ? Int(Double(native.width) * fit) / 2 * 2 : 1280
        let height = native.height > 0 ? Int(Double(native.height) * fit) / 2 * 2 : 720
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000] as [String: Any],
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        self.writer = writer
        self.input = input
        // Unplugged half way: the recording goes on without it, and the camera file ends there.
        disconnect = NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: device, queue: .main) { _ in
            MainActor.assumeIsolated {
                Monitor.panelActions.flash(L("Kamera çıkarıldı; kayıt kamerasız sürüyor", "The camera was unplugged; recording goes on without it"))
            }
        }
        sessionQueue.async { [self] in session.startRunning() }
        Task { @MainActor in self.showPreview() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let writer, let input, !paused else { return }
        let time = buffer.presentationTimeStamp
        if writer.status == .unknown {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: time)
            // The capture session's clock, moved onto the host clock the screen uses.
            let host = CMSyncConvertTime(time, from: session.synchronizationClock ?? CMClockGetHostTimeClock(), to: CMClockGetHostTimeClock())
            lock.withLock { first = host }
        }
        guard writer.status == .writing, input.isReadyForMoreMediaData else { return }
        if offset == .zero { input.append(buffer); return }
        var timing = CMSampleTimingInfo()
        guard CMSampleBufferGetSampleTimingInfo(buffer, at: 0, timingInfoOut: &timing) == noErr else { return }
        timing.presentationTimeStamp = CMTimeSubtract(timing.presentationTimeStamp, offset)
        if timing.decodeTimeStamp.isValid { timing.decodeTimeStamp = CMTimeSubtract(timing.decodeTimeStamp, offset) }
        var moved: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                                              sampleBufferOut: &moved)
        if let moved { input.append(moved) }
    }

    /// Stops and returns the first frame's host time in seconds (nil if nothing was written).
    func stop() async -> Double? {
        if let disconnect { NotificationCenter.default.removeObserver(disconnect) }
        disconnect = nil
        // stopRunning blocks until the camera is off: not on the main thread.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            sessionQueue.async { [self] in session.stopRunning(); done.resume() }
        }
        await MainActor.run { hidePreview() }
        let written: Bool = await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard let writer, writer.status == .writing else { continuation.resume(returning: false); return }
                input?.markAsFinished()
                writer.finishWriting { [self] in continuation.resume(returning: self.writer?.status == .completed) }
            }
        }
        let start = lock.withLock { first }
        return written && start.isValid ? start.seconds : nil
    }

    // MARK: The live bubble

    @MainActor
    private func showPreview() {
        let side: CGFloat = 150
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let panel = NSPanel(contentRect: NSRect(x: screen.maxX - side - 24, y: screen.minY + 24, width: side, height: side),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = NSView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        view.wantsLayer = true
        view.layer?.cornerRadius = side / 2
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 3
        view.layer?.borderColor = NSColor.white.cgColor
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        view.layer?.addSublayer(layer)
        panel.contentView = view
        panel.orderFrontRegardless()
        preview = panel
    }

    @MainActor
    private func hidePreview() {
        preview?.orderOut(nil)
        preview = nil
    }
}
