// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import AVFoundation

/// Where the pointer was during a recording, and where it clicked. Positions are in the recorded area's pixels,
/// origin top-left; times are seconds from the first frame. Kept apart from the video so the pointer can be redrawn
/// smooth and larger, and so clicks can drive the automatic zoom.
struct RecTrack: Codable, Sendable {
    struct Point: Codable, Sendable {
        var t: Double
        var x: Double
        var y: Double
    }

    /// The pointer's look changing: an index into the recording's cursor images.
    struct Shape: Codable, Sendable {
        var t: Double
        var index: Int
    }

    /// A shortcut pressed (⌘C, ⌃⌥R, ↩…): what it looked like, never ordinary typing.
    struct Key: Codable, Sendable {
        var t: Double
        var text: String
    }

    var moves: [Point] = []
    var clicks: [Point] = []
    var shapes: [Shape] = []
    var keys: [Key] = []
    /// When ordinary keys were typed, without what they were: lets the editor speed up typing.
    var typing: [Double] = []
    /// For each moment in `typing`: 0 a letter, 1 delete, 2 space / return / tab (for the iPhone-like key sounds).
    var typingKinds: [Int] = []
    /// Where the text cursor was while typing (centre of the caret, in the recorded area's pixels), so the camera
    /// can follow the typing the way it follows the pointer.
    var carets: [Point] = []

    init() {}

    init(moves: [Point], clicks: [Point]) {
        self.moves = moves
        self.clicks = clicks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        moves = try c.decodeIfPresent([Point].self, forKey: .moves) ?? []
        clicks = try c.decodeIfPresent([Point].self, forKey: .clicks) ?? []
        shapes = try c.decodeIfPresent([Shape].self, forKey: .shapes) ?? []
        keys = try c.decodeIfPresent([Key].self, forKey: .keys) ?? []
        typing = try c.decodeIfPresent([Double].self, forKey: .typing) ?? []
        typingKinds = try c.decodeIfPresent([Int].self, forKey: .typingKinds) ?? []
        carets = try c.decodeIfPresent([Point].self, forKey: .carets) ?? []
    }
}

/// One pointer image seen during the recording (arrow, I-beam, hand…), in points, with its hot spot.
struct RecCursor: Codable, Sendable {
    var file: String
    var width: Double
    var height: Double
    var hotX: Double
    var hotY: Double
}

/// One recording on disk: a folder with `video.mov` and `recording.json`.
struct RecMeta: Codable, Sendable {
    var id: UUID
    var created: Date
    var duration: Double
    /// The video's size in pixels.
    var width: Int
    var height: Int
    /// Pixels per point of the screen it came from.
    var scale: Double
    var track: RecTrack
    var edit: RecEdit
    var cursors: [RecCursor] = []
    /// The camera's own file starts this many seconds after the screen's first frame (nil: no camera).
    var cameraOffset: Double?
    /// A recorded window's own corner radius in video pixels: the frame's corners never round less than this, or
    /// the window's transparent corners would show black.
    var windowCorner: Double?
}

/// The look of a recording: frame, pointer, zoom. Saved with it and remembered for the next one.
struct RecStyle: Codable, Sendable, Equatable {
    var background = 0
    /// Room around the video, as a share of its width.
    var padding = 0.07
    /// Corner radius, as a share of the video's width.
    var radius = 0.012
    var shadow = true
    var cursorSize = 2.4
    var smoothCursor = true
    var clickRings = false
    var autoZoom = true
    var zoomLevel = 1.8
    /// The pointer's press-and-rebound on a click.
    var clickBounce = true
    /// A click sound on every click, and a soft tap on every key typed.
    var clickSound = true
    var keySound = true
    /// Levels, 0…1: the Mac's sound, the microphone, and the click and key sounds.
    var soundVolume = 1.0
    var micVolume = 1.0
    var effectsVolume = 0.8
    /// The pointer fades out after 2 s without moving.
    var hideIdleCursor = true
    var motionBlur = true
    /// "auto" (the recording's own shape), "16:9", "9:16", "1:1" or "4:3".
    var aspect = "auto"
    /// Shortcuts pressed, shown at the bottom.
    var showKeys = true
    var camera = true
    /// The camera bubble's height, as a share of the frame's.
    var cameraSize = 0.22
    /// "bottomRight", "bottomLeft", "topRight", "topLeft".
    var cameraCorner = "bottomRight"
    var cameraCircle = true
    /// 0 square corners … 0.5 a circle.
    var cameraRoundness = 0.5
    var cameraMirror = true
    /// "gradient", "solid", "wallpaper" or "image".
    var backgroundKind = "gradient"
    var solidColor = "#1C1C1E"
    /// The wallpaper or picture behind, for those kinds.
    var backgroundImage = ""
    /// 0…1.
    var backgroundBlur = 0.0
    var showCaptions = true
    /// Takes the low hum and the hiss between words out of the microphone (see `RecVoiceCleaner`).
    var cleanMic = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RecStyle()
        background = try c.decodeIfPresent(Int.self, forKey: .background) ?? d.background
        padding = try c.decodeIfPresent(Double.self, forKey: .padding) ?? d.padding
        radius = try c.decodeIfPresent(Double.self, forKey: .radius) ?? d.radius
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? d.shadow
        cursorSize = try c.decodeIfPresent(Double.self, forKey: .cursorSize) ?? d.cursorSize
        smoothCursor = try c.decodeIfPresent(Bool.self, forKey: .smoothCursor) ?? d.smoothCursor
        clickRings = try c.decodeIfPresent(Bool.self, forKey: .clickRings) ?? d.clickRings
        autoZoom = try c.decodeIfPresent(Bool.self, forKey: .autoZoom) ?? d.autoZoom
        zoomLevel = try c.decodeIfPresent(Double.self, forKey: .zoomLevel) ?? d.zoomLevel
        clickBounce = try c.decodeIfPresent(Bool.self, forKey: .clickBounce) ?? d.clickBounce
        clickSound = try c.decodeIfPresent(Bool.self, forKey: .clickSound) ?? d.clickSound
        keySound = try c.decodeIfPresent(Bool.self, forKey: .keySound) ?? d.keySound
        soundVolume = try c.decodeIfPresent(Double.self, forKey: .soundVolume) ?? d.soundVolume
        micVolume = try c.decodeIfPresent(Double.self, forKey: .micVolume) ?? d.micVolume
        effectsVolume = try c.decodeIfPresent(Double.self, forKey: .effectsVolume) ?? d.effectsVolume
        hideIdleCursor = try c.decodeIfPresent(Bool.self, forKey: .hideIdleCursor) ?? d.hideIdleCursor
        motionBlur = try c.decodeIfPresent(Bool.self, forKey: .motionBlur) ?? d.motionBlur
        aspect = try c.decodeIfPresent(String.self, forKey: .aspect) ?? d.aspect
        showKeys = try c.decodeIfPresent(Bool.self, forKey: .showKeys) ?? d.showKeys
        camera = try c.decodeIfPresent(Bool.self, forKey: .camera) ?? d.camera
        cameraSize = try c.decodeIfPresent(Double.self, forKey: .cameraSize) ?? d.cameraSize
        cameraCorner = try c.decodeIfPresent(String.self, forKey: .cameraCorner) ?? d.cameraCorner
        cameraCircle = try c.decodeIfPresent(Bool.self, forKey: .cameraCircle) ?? d.cameraCircle
        cameraRoundness = try c.decodeIfPresent(Double.self, forKey: .cameraRoundness) ?? (cameraCircle ? 0.5 : 0.18)
        cameraMirror = try c.decodeIfPresent(Bool.self, forKey: .cameraMirror) ?? d.cameraMirror
        backgroundKind = try c.decodeIfPresent(String.self, forKey: .backgroundKind) ?? d.backgroundKind
        solidColor = try c.decodeIfPresent(String.self, forKey: .solidColor) ?? d.solidColor
        backgroundImage = try c.decodeIfPresent(String.self, forKey: .backgroundImage) ?? d.backgroundImage
        backgroundBlur = try c.decodeIfPresent(Double.self, forKey: .backgroundBlur) ?? d.backgroundBlur
        showCaptions = try c.decodeIfPresent(Bool.self, forKey: .showCaptions) ?? d.showCaptions
        cleanMic = try c.decodeIfPresent(Bool.self, forKey: .cleanMic) ?? d.cleanMic
    }

    /// Width ÷ height of the finished frame, nil for the recording's own shape.
    var aspectRatio: Double? {
        switch aspect {
        case "16:9": 16.0 / 9
        case "9:16": 9.0 / 16
        case "1:1": 1
        case "4:3": 4.0 / 3
        default: nil
        }
    }

    static var saved: RecStyle {
        guard let data = UserDefaults.standard.data(forKey: "rec.style"),
              let style = try? JSONDecoder().decode(RecStyle.self, from: data) else { return RecStyle() }
        return style
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: "rec.style") }
    }
}

/// A stretch of the recording shown closer, following the pointer.
struct RecZoom: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var scale: Double
    /// Where it looks (0…1 of the picture); nil follows the pointer.
    var focusX: Double?
    var focusY: Double?
}

/// A stretch played faster (typing, waiting for something to load).
struct RecSpeed: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var rate: Double
}

/// One line of captions.
struct RecCaption: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String
}

/// A note on the video for a while: a label at a spot (0…1 of the frame), optionally with an arrow to another.
struct RecNote: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String
    var x = 0.5
    var y = 0.2
    var arrow = false
    var toX = 0.5
    var toY = 0.5
}

/// A stretch taken out of the recording.
struct RecCut: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
}

/// Everything changed in the editor; the video itself is never touched.
struct RecEdit: Codable, Sendable, Equatable {
    /// Zooms planned from the clicks (see `RecZoomPlanner`).
    static func autoZooms(meta: RecMeta) -> [RecZoom] {
        RecZoomPlanner.plan(clicks: meta.track.clicks, carets: meta.track.carets, size: CGSize(width: meta.width, height: meta.height), duration: meta.duration)
    }

    var style = RecStyle.saved
    var zooms: [RecZoom] = []
    var speeds: [RecSpeed] = []
    var cuts: [RecCut] = []
    var captions: [RecCaption] = []
    var notes: [RecNote] = []
    /// Kept part, in seconds of the recording; `trimEnd` 0 means the end.
    var trimStart = 0.0
    var trimEnd = 0.0
    /// Set once the zooms were made from the clicks, so a user's deletions stay deleted.
    var zoomsMade = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = try c.decodeIfPresent(RecStyle.self, forKey: .style) ?? RecStyle()
        zooms = try c.decodeIfPresent([RecZoom].self, forKey: .zooms) ?? []
        speeds = try c.decodeIfPresent([RecSpeed].self, forKey: .speeds) ?? []
        cuts = try c.decodeIfPresent([RecCut].self, forKey: .cuts) ?? []
        captions = try c.decodeIfPresent([RecCaption].self, forKey: .captions) ?? []
        notes = try c.decodeIfPresent([RecNote].self, forKey: .notes) ?? []
        trimStart = try c.decodeIfPresent(Double.self, forKey: .trimStart) ?? 0
        trimEnd = try c.decodeIfPresent(Double.self, forKey: .trimEnd) ?? 0
        zoomsMade = try c.decodeIfPresent(Bool.self, forKey: .zoomsMade) ?? false
    }

    /// Speed-ups and cuts on one list: a cut is a stretch played infinitely fast.
    var timeSegments: [RecSpeed] {
        speeds + cuts.map { RecSpeed(id: $0.id, start: $0.start, end: $0.end, rate: .infinity) }
    }

    /// Stretches of steady typing (keys less than 1.2 s apart, at least 2 s long), to play 3× faster.
    static func typingSpeeds(_ typing: [Double]) -> [RecSpeed] {
        var speeds: [RecSpeed] = []
        var start: Double?
        var last = -10.0
        for t in typing.sorted() {
            if t - last > 1.2 {
                if let s = start, last - s >= 2 { speeds.append(RecSpeed(start: s, end: last + 0.3, rate: 3)) }
                start = t
            }
            last = t
        }
        if let s = start, last - s >= 2 { speeds.append(RecSpeed(start: s, end: last + 0.3, rate: 3)) }
        return speeds
    }

}


enum RecStore {
    /// ~/Library/Application Support/Nabiz/Recordings
    static var folder: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz/Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func folder(for id: UUID) -> URL { folder.appendingPathComponent(id.uuidString, isDirectory: true) }
    static func video(for id: UUID) -> URL { folder(for: id).appendingPathComponent("video.mov") }

    /// One write at a time, in the order asked: an older save can never land after a newer one.
    private static let writer = DispatchQueue(label: "nabiz.rec.save", qos: .utility)

    /// Writes now (after any save still queued).
    static func save(_ meta: RecMeta) {
        writer.sync { write(meta) }
    }

    /// Writes in the background, in order.
    static func saveLater(_ meta: RecMeta) {
        writer.async { write(meta) }
    }

    private static func write(_ meta: RecMeta) {
        let url = folder(for: meta.id).appendingPathComponent("recording.json")
        if let data = try? JSONEncoder().encode(meta) { try? data.write(to: url, options: .atomic) }
    }

    private static func draft(for id: UUID) -> URL { folder(for: id).appendingPathComponent("draft.json") }

    /// What a running recording has noticed so far; only the next launch reads it, after a crash or forced quit.
    static func saveDraft(_ meta: RecMeta) {
        guard FileManager.default.fileExists(atPath: folder(for: meta.id).path),
              let data = try? JSONEncoder().encode(meta) else { return }
        try? data.write(to: draft(for: meta.id), options: .atomic)
    }

    static func removeDraft(_ id: UUID) {
        try? FileManager.default.removeItem(at: draft(for: id))
    }

    /// How much of a video plays, in seconds: for one cut off half way, up to its last whole piece.
    static func playableDuration(_ url: URL) async -> Double? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), let track = tracks.first,
              let range = try? await track.load(.timeRange) else { return nil }
        let seconds = range.duration.seconds
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    /// At launch: a recording cut off by a crash, a forced quit or a power cut goes back in the list with the
    /// pointer noticed up to its last draft; a folder a failed start left empty goes. Returns how many came back.
    /// Never while recording.
    static func recoverUnfinished() async -> Int {
        let fm = FileManager.default
        let ids = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).compactMap(UUID.init(uuidString:))
        var recovered = 0
        for id in ids {
            let dir = folder(for: id)
            if fm.fileExists(atPath: dir.appendingPathComponent("recording.json").path) {
                removeDraft(id)
                continue
            }
            let created = (try? dir.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            guard Date().timeIntervalSince(created) > 60 else { continue }
            guard let kept = await playableDuration(video(for: id)), kept > 0.3 else {
                // Nothing playable: a start that failed, or a crash before the first piece was written.
                delete(id)
                continue
            }
            var meta: RecMeta
            if let data = try? Data(contentsOf: draft(for: id)), let saved = try? JSONDecoder().decode(RecMeta.self, from: data) {
                meta = saved
            } else {
                // Cut off before the first draft: the video alone, without the pointer.
                let asset = AVURLAsset(url: video(for: id))
                guard let track = try? await asset.loadTracks(withMediaType: .video).first,
                      let natural = try? await track.load(.naturalSize) else { continue }
                meta = RecMeta(id: id, created: created, duration: kept, width: Int(natural.width), height: Int(natural.height),
                               scale: 2, track: RecTrack(), edit: RecEdit())
            }
            meta.duration = kept
            save(meta)
            removeDraft(id)
            recovered += 1
        }
        return recovered
    }

    static func load(_ id: UUID) -> RecMeta? {
        let url = folder(for: id).appendingPathComponent("recording.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RecMeta.self, from: data)
    }

    /// Recordings, newest first.
    static func all() -> [RecMeta] {
        let ids = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return ids.compactMap(UUID.init(uuidString:)).compactMap(load).sorted { $0.created > $1.created }
    }

    static func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: folder(for: id))
    }

    /// Moves a recording to the Trash (it can still be put back from there).
    static func trash(_ id: UUID) -> Bool {
        (try? FileManager.default.trashItem(at: folder(for: id), resultingItemURL: nil)) != nil
    }
}
