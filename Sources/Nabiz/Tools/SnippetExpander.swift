// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Carbon.HIToolbox

/// Snippets typed anywhere: the prefix and a snippet's keyword (";sig") are replaced by the snippet as soon as the
/// last letter is typed. Off by default; needs Accessibility. Only the last few letters typed are kept, in memory,
/// to spot a keyword — never written anywhere. Password fields and password managers are skipped.
@MainActor
final class SnippetExpander {
    static let shared = SnippetExpander()

    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private var appObserver: NSObjectProtocol?
    private var inputSourceObserver: NSObjectProtocol?
    /// An input method (Japanese, Chinese, Korean…) is on: what it composes isn't the letters typed, so keywords are
    /// not watched for until a plain keyboard layout is back.
    private var composing = false
    /// The letters typed since the last click, app switch or non-typing key.
    private var typed = ""
    /// Our own backspaces and paste are passing through: not typing.
    private var expanding = false
    private static let keep = 64

    /// Starts or stops listening, following the setting and the permission.
    func update() {
        let on = Prefs.bool(Prefs.snippetExpand) && AXIsProcessTrusted()
        if on && keyMonitor == nil { start() } else if !on && keyMonitor != nil { stop() }
    }

    private func start() {
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = event.keyCode, flags = event.modifierFlags, characters = event.characters
            MainActor.assumeIsolated { SnippetExpander.shared.typedKey(keyCode, flags: flags, characters: characters) }
        }
        // A click or a drag can move the cursor anywhere, so what was typed before no longer sits in front of it.
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged]) { _ in
            MainActor.assumeIsolated { SnippetExpander.shared.typed = "" }
        }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                        object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SnippetExpander.shared.typed = "" }
        }
        composing = Self.inputMethodIsOn()
        inputSourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                SnippetExpander.shared.composing = SnippetExpander.inputMethodIsOn()
                SnippetExpander.shared.typed = ""
            }
        }
    }

    private func stop() {
        [keyMonitor, mouseMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        keyMonitor = nil
        mouseMonitor = nil
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        appObserver = nil
        if let inputSourceObserver { DistributedNotificationCenter.default().removeObserver(inputSourceObserver) }
        inputSourceObserver = nil
        typed = ""
    }

    private func typedKey(_ keyCode: UInt16, flags: NSEvent.ModifierFlags, characters: String?) {
        guard !expanding else { return }
        if composing { typed = ""; return }
        switch Self.effect(of: keyCode, flags: flags) {
        case .reset: typed = ""; return
        case .backspace: if !typed.isEmpty { typed.removeLast() }; return
        case .type: break
        }
        guard let characters, !characters.isEmpty else { return }
        typed = String((typed + characters).suffix(Self.keep))
        guard let (snippet, length) = Self.match(typed, prefix: Prefs.string(Prefs.snippetPrefix), in: LauncherStore.shared.snippets) else { return }
        let trigger = String(typed.suffix(length))
        typed = ""
        expand(snippet, trigger: trigger)
    }

    enum KeyEffect: Equatable { case type, backspace, reset }

    /// What a key does to the word being typed. Only a plain (or Shift) Delete takes one letter back: ⌥⌫ takes a
    /// word, ⌘⌫ a line and Fn-⌫ the letter after the cursor, so after those the letters kept no longer match the
    /// field, and a later keyword would take out too much. Shortcuts, arrows, Return, Tab and Escape end the word.
    static func effect(of keyCode: UInt16, flags: NSEvent.ModifierFlags) -> KeyEffect {
        if !flags.intersection([.command, .control]).isEmpty { return .reset }
        switch Int(keyCode) {
        case kVK_Delete:
            return flags.intersection([.option, .function]).isEmpty ? .backspace : .reset
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Tab, kVK_Escape, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
             kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete:
            return .reset
        default:
            return .type
        }
    }

    /// The selected input source composes text (an input method) rather than being a plain keyboard layout.
    private static func inputMethodIsOn() -> Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let type = TISGetInputSourceProperty(source, kTISPropertyInputSourceType) else { return false }
        let value = Unmanaged<CFString>.fromOpaque(type).takeUnretainedValue() as String
        return value == (kTISTypeKeyboardInputMode as String) || value == (kTISTypeKeyboardInputMethodWithoutModes as String)
    }

    /// The snippet whose prefix + keyword ends what was typed (the longest, if several do), and how many characters
    /// that trigger is. Without a prefix the keyword must start a word, so "tarih" doesn't fire inside "tarihi".
    /// A snippet with an {argument} that has no default is skipped: typing in another app leaves nowhere to ask for
    /// it, and pasting it with a hole in the middle is worse than leaving the keyword alone. From the launcher it asks.
    static func match(_ typed: String, prefix: String, in snippets: [Snippet]) -> (Snippet, Int)? {
        let hits = snippets.compactMap { snippet -> (Snippet, Int)? in
            let keyword = snippet.keyword.trimmingCharacters(in: .whitespaces)
            guard !keyword.isEmpty, snippet.arguments.allSatisfy({ $0.defaultValue != nil }) else { return nil }
            let trigger = prefix + keyword
            guard typed.hasSuffix(trigger) else { return nil }
            if prefix.isEmpty, let before = typed.dropLast(trigger.count).last, before.isLetter || before.isNumber { return nil }
            return (snippet, trigger.count)
        }
        return hits.max { $0.1 < $1.1 }
    }

    private func expand(_ snippet: Snippet, trigger: String) {
        guard !IsSecureEventInputEnabled(), !Self.frontIsExcluded() else { return }
        // Arguments take their defaults; {selection} is empty, since typing the keyword replaced any selection.
        let (text, back) = snippet.expandedWithCursor
        expanding = true
        Task {
            defer { expanding = false }
            // Let the last letter land before taking the keyword back out.
            try? await Task.sleep(for: .milliseconds(30))
            // Asked off the main thread: a busy app answering slowly mustn't stall typing everywhere.
            guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                  await Task.detached(operation: { Self.focusAccepts(trigger, pid: pid) }).value else { return }
            for _ in 0..<trigger.count { Paster.key(CGKeyCode(kVK_Delete)) }
            try? await Task.sleep(for: .milliseconds(40))
            Paster.paste(text, cursorBack: back, delay: .zero)
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// The cursor is in a text field that isn't a password field and, when the app tells, the keyword really sits
    /// right before the cursor. Anything unclear (no answer, a list, a canvas, a game) means no: backspaces sent
    /// there would delete the wrong things.
    nonisolated private static func focusAccepts(_ trigger: String, pid: pid_t) -> Bool {
        // A hung app gets a fifth of a second, not the six-second default. Asked of the app in front rather than the
        // system-wide element, whose timeout would change every other Accessibility call too.
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.2)
        if string(element, kAXSubroleAttribute) == (kAXSecureTextFieldSubrole as String) { return false }
        let textRoles = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"] as [String]
        let textRole = string(element, kAXRoleAttribute).map(textRoles.contains) == true
        let hasCursor = settable(element, kAXSelectedTextRangeAttribute)
        let value = string(element, kAXValueAttribute)
        // A settable value alone could be a slider's number; it has to be text.
        guard textRole || hasCursor || (value != nil && settable(element, kAXValueAttribute)) else { return false }
        var rangeValue: CFTypeRef?
        var range = CFRange()
        guard let value,
              AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID(),
              AXValueGetValue(unsafeDowncast(rangeValue, to: AXValue.self), .cfRange, &range) else {
            // Some editors don't share their text or cursor; a field that says it is one is still one to type in.
            return textRole || hasCursor
        }
        return textBeforeCursor(value, location: range.location, length: range.length, endsWith: trigger)
    }

    /// The text up to the cursor (`location` in UTF-16 units, as Accessibility gives it) ends with `trigger`, and
    /// nothing is selected.
    nonisolated static func textBeforeCursor(_ value: String, location: Int, length: Int, endsWith trigger: String) -> Bool {
        let text = value as NSString
        guard length == 0, location >= 0, location <= text.length else { return false }
        return text.substring(to: location).hasSuffix(trigger)
    }

    nonisolated private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func settable(_ element: AXUIElement, _ attribute: String) -> Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success && settable.boolValue
    }

    /// Password managers and the apps the clipboard history skips.
    private static func frontIsExcluded() -> Bool {
        guard let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        let excluded = Set(ClipboardHistory.defaultExcluded).union(Prefs.string(Prefs.clipboardExcluded).split(separator: ",").map(String.init))
        return excluded.contains(bundle)
    }
}
