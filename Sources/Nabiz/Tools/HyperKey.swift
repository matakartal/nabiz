// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem

/// Caps Lock as a Hyper key: held, it adds ⌃⌥⇧⌘ to the key pressed with it, a combination no app uses, so shortcuts
/// of your own never clash (give a launcher row one with ⌘K). Tapped alone it can be Escape. macOS is asked to send F18
/// for Caps Lock (`hidutil`, for this login only, no administrator rights) and an event tap turns F18 into the
/// modifiers. Off by default; needs Accessibility. Quitting Nabız gives Caps Lock back.
@MainActor
final class HyperKey {
    static let shared = HyperKey()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Caps Lock is down.
    fileprivate var held = false
    /// Another key was pressed while it was down, so letting go isn't a tap.
    fileprivate var used = false
    fileprivate var pressedAt = Date.distantPast
    private var checkedLeftover = false

    /// Caps Lock and F18 as `hidutil` names keys: usage page 7 (keyboard), usages 0x39 and 0x6D.
    nonisolated static let capsLock: UInt64 = 0x7_0000_0039
    nonisolated static let f18: UInt64 = 0x7_0000_006D

    func update() {
        let wanted = Prefs.bool(Prefs.hyperKey) && AXIsProcessTrusted()
        if wanted && tap == nil { start() } else if !wanted && tap != nil { stop() }
        // A crash or a forced quit can leave Caps Lock sending F18 with nothing to read it: give it back once.
        if !wanted && !checkedLeftover {
            checkedLeftover = true
            Task.detached { Self.remap(on: false) }
        }
    }

    /// Gives Caps Lock back; called when Nabız quits.
    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        held = false
        Self.remap(on: false)
    }

    private func start() {
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        // At the HID level, before the system and other apps look for their shortcuts, so they see the modifiers too.
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: hyperTapCallback, userInfo: nil)
                ?? CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                     eventsOfInterest: mask, callback: hyperTapCallback, userInfo: nil) else { return }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        Self.capsLockOff()
        Task.detached { Self.remap(on: true) }
    }

    fileprivate func reenable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    /// Escape for a quick tap of Caps Lock alone.
    fileprivate func tapped() {
        guard !used, Date().timeIntervalSince(pressedAt) < 0.35 else { return }
        // Two taps switch the keyboard; then a single tap is nothing, not Escape.
        if Prefs.string(Prefs.inputSwitchKey) == "capsLock" {
            KeyboardLanguage.shared.tapped()
            return
        }
        guard Prefs.bool(Prefs.hyperEscape) else { return }
        for down in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Escape), keyDown: down)?.post(tap: .cghidEventTap)
        }
    }

    /// Caps Lock was on when it stopped being Caps Lock: it would stay on, typing capitals, with no key to turn it off.
    private static func capsLockOff() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else { return }
        defer { IOServiceClose(connect) }
        IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), false)
    }

    // MARK: Caps Lock → F18 (hidutil)

    /// Adds or takes out Caps Lock → F18, keeping any other key mapping the user made with `hidutil`.
    nonisolated static func remap(on: Bool) {
        let current = mappings(fromHidutil: Shell.run("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"], usePath: false, timeout: 5).output)
        let wanted = merged(current, on: on)
        guard wanted.map({ "\($0.src)>\($0.dst)" }) != current.map({ "\($0.src)>\($0.dst)" }) else { return }
        Shell.run("/usr/bin/hidutil", ["property", "--set", json(wanted)], usePath: false, timeout: 5)
    }

    /// The mappings in `hidutil property --get UserKeyMapping`'s output, in order, each once (it prints them for every
    /// keyboard device); none for "(null)".
    nonisolated static func mappings(fromHidutil output: String) -> [(src: UInt64, dst: UInt64)] {
        var seen = Set<String>()
        return output.components(separatedBy: "}").compactMap { block -> (src: UInt64, dst: UInt64)? in
            func value(_ key: String) -> UInt64? {
                guard let range = block.range(of: "\(key) = ") else { return nil }
                return UInt64(block[range.upperBound...].prefix { $0.isNumber })
            }
            guard let src = value("HIDKeyboardModifierMappingSrc"), let dst = value("HIDKeyboardModifierMappingDst"),
                  seen.insert("\(src)>\(dst)").inserted else { return nil }
            return (src, dst)
        }
    }

    /// The user's own mappings with Caps Lock → F18 added (replacing whatever Caps Lock did) or taken out.
    nonisolated static func merged(_ current: [(src: UInt64, dst: UInt64)], on: Bool) -> [(src: UInt64, dst: UInt64)] {
        if on { return current.filter { $0.src != capsLock } + [(capsLock, f18)] }
        return current.filter { !($0.src == capsLock && $0.dst == f18) }
    }

    nonisolated static func json(_ mappings: [(src: UInt64, dst: UInt64)]) -> String {
        let items = mappings.map { "{\"HIDKeyboardModifierMappingSrc\":\($0.src),\"HIDKeyboardModifierMappingDst\":\($0.dst)}" }
        return "{\"UserKeyMapping\":[\(items.joined(separator: ","))]}"
    }
}

private func hyperTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { HyperKey.shared.reenable() }
        return Unmanaged.passUnretained(event)
    }
    let isF18 = event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_F18)
    let isDown = type == .keyDown, isUp = type == .keyUp
    let addModifiers = MainActor.assumeIsolated { () -> Bool in
        let hyper = HyperKey.shared
        if isF18 {
            if isDown, !hyper.held {
                hyper.held = true
                hyper.used = false
                hyper.pressedAt = Date()
            } else if isUp {
                hyper.held = false
                hyper.tapped()
            }
            return false
        }
        if hyper.held && isDown { hyper.used = true }
        return hyper.held
    }
    // Caps Lock itself never reaches an app.
    if isF18 { return nil }
    if addModifiers { event.flags.formUnion([.maskControl, .maskAlternate, .maskShift, .maskCommand]) }
    return Unmanaged.passUnretained(event)
}
