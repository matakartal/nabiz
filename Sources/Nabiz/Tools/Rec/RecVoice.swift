// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AVFoundation
import MediaToolbox

/// Cleans up a voice, one channel at a time: a high-pass filter takes out the hum and rumble under speech
/// (desk knocks, fans, mains hum), then a gentle downward expander turns the room's hiss down between words. The
/// gain glides (fast to open, slow to close) so a word's start isn't clipped and nothing clicks.
struct RecVoiceCleaner: Sendable {
    /// A second-order filter (transposed direct form II), normalised so a0 is 1.
    struct Biquad: Sendable, Equatable {
        var b0: Float, b1: Float, b2: Float, a1: Float, a2: Float

        /// A Butterworth high-pass (the Audio EQ Cookbook's), with the cutoff kept below Nyquist.
        static func highPass(cutoff: Double, sampleRate: Double, q: Double = 0.5.squareRoot()) -> Biquad {
            let w0 = 2 * Double.pi * min(cutoff, sampleRate * 0.45) / max(sampleRate, 1)
            let cosine = cos(w0), alpha = sin(w0) / (2 * q), a0 = 1 + alpha
            return Biquad(b0: Float((1 + cosine) / 2 / a0), b1: Float(-(1 + cosine) / a0), b2: Float((1 + cosine) / 2 / a0),
                          a1: Float(-2 * cosine / a0), a2: Float((1 - alpha) / a0))
        }
    }

    /// Speech has nothing useful below this.
    static let cutoff = 80.0
    /// About −45 dBFS: a quiet room's hiss sits under it, a voice well above.
    static let threshold: Float = 0.0056
    /// Each dB under the threshold is turned down this many dB more (gentle, not a hard gate).
    static let ratio: Float = 2.5
    /// At most this much quieter, so the room still sounds like a room rather than switching off.
    static let floorDB: Float = -18

    /// The level to aim for at an envelope `level` (peak, 0…1): 1 above the threshold, less below it.
    static func gain(level: Float) -> Float {
        guard level < threshold else { return 1 }
        let under = 20 * log10(max(level, 1e-9) / threshold)
        return pow(10, max(under * (ratio - 1), floorDB) / 20)
    }

    let filter: Biquad
    private var z1: Float = 0, z2: Float = 0
    private var envelope: Float = 0
    private var target: Float = 1
    private(set) var currentGain: Float = 1
    private var counter = 0
    private let envelopeAttack: Float, envelopeRelease: Float, gainAttack: Float, gainRelease: Float

    init(sampleRate: Double) {
        let rate = max(sampleRate, 1)
        // One-pole smoothing that covers ~63% of the way in `ms` milliseconds.
        func coefficient(_ ms: Double) -> Float { Float(1 - exp(-1 / (ms / 1000 * rate))) }
        filter = .highPass(cutoff: Self.cutoff, sampleRate: rate)
        envelopeAttack = coefficient(1)
        envelopeRelease = coefficient(60)
        gainAttack = coefficient(4)
        gainRelease = coefficient(140)
    }

    /// Cleans `count` samples in place. Real-time safe: no allocation, no locks.
    mutating func process(_ samples: UnsafeMutablePointer<Float>, count: Int) {
        for i in 0..<max(count, 0) {
            let x = samples[i]
            let y = filter.b0 * x + z1
            z1 = filter.b1 * x - filter.a1 * y + z2
            z2 = filter.b2 * x - filter.a2 * y
            let level = abs(y)
            envelope += (level > envelope ? envelopeAttack : envelopeRelease) * (level - envelope)
            // The target needs a log and a power: every 16 samples is plenty, the glide below smooths the steps.
            if counter & 15 == 0 { target = Self.gain(level: envelope) }
            counter &+= 1
            currentGain += (target > currentGain ? gainAttack : gainRelease) * (target - currentGain)
            samples[i] = y * currentGain
        }
        // Long silence leaves tiny values that are slow on the CPU; they're inaudible, so they go.
        if abs(z1) < 1e-20 { z1 = 0 }
        if abs(z2) < 1e-20 { z2 = 0 }
        if envelope < 1e-20 { envelope = 0 }
    }

    mutating func process(_ samples: inout [Float]) {
        samples.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress { process(base, count: buffer.count) }
        }
    }
}

/// The cleaner on the microphone's track while it plays and exports, through an audio processing tap.
enum RecVoiceTap {
    /// A new tap, or nil if Core Media won't make one (the sound then plays as recorded).
    static func make() -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: nil,
            init: { _, _, storage in
                storage.pointee = Unmanaged.passRetained(RecVoiceTapState()).toOpaque()
            },
            finalize: { tap in
                Unmanaged<RecVoiceTapState>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
            },
            prepare: { tap, _, format in
                RecVoiceTap.state(tap).prepare(format.pointee)
            },
            unprepare: { tap in
                RecVoiceTap.state(tap).unprepare()
            },
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut) == noErr else { return }
                RecVoiceTap.state(tap).process(buffers, frames: framesOut.pointee)
            })
        var tap: MTAudioProcessingTap?
        // Before the mix's volume, so the threshold is measured on the voice as it was recorded.
        guard MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PreEffects, &tap) == noErr else {
            return nil
        }
        return tap
    }

    fileprivate static func state(_ tap: MTAudioProcessingTap) -> RecVoiceTapState {
        Unmanaged<RecVoiceTapState>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    }
}

/// One cleaner per channel. Only the tap's own callbacks touch it, and Core Media calls them one at a time.
private final class RecVoiceTapState: @unchecked Sendable {
    private var cleaners: [RecVoiceCleaner] = []

    /// Float samples, one buffer per channel, is what Core Media normally hands a tap. Anything else is passed
    /// through untouched rather than guessed at.
    func prepare(_ format: AudioStreamBasicDescription) {
        let flags = format.mFormatFlags
        guard format.mFormatID == kAudioFormatLinearPCM, flags & kAudioFormatFlagIsFloat != 0,
              flags & kAudioFormatFlagIsNonInterleaved != 0, flags & kAudioFormatFlagIsBigEndian == 0,
              format.mBitsPerChannel == 32, format.mSampleRate > 0, format.mChannelsPerFrame > 0 else {
            cleaners = []
            return
        }
        cleaners = Array(repeating: RecVoiceCleaner(sampleRate: format.mSampleRate), count: Int(format.mChannelsPerFrame))
    }

    func unprepare() { cleaners = [] }

    func process(_ list: UnsafeMutablePointer<AudioBufferList>, frames: CMItemCount) {
        guard !cleaners.isEmpty else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        for index in 0..<min(buffers.count, cleaners.count) {
            guard let data = buffers[index].mData else { continue }
            let count = min(Int(buffers[index].mDataByteSize) / MemoryLayout<Float>.size, Int(frames))
            cleaners[index].process(data.assumingMemoryBound(to: Float.self), count: count)
        }
    }
}
