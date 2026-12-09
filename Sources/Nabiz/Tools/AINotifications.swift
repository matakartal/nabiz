// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import UserNotifications

extension Notification.Name {
    /// An answer finished (object: the chat's id; userInfo "stopped", "failed").
    static let aiAnswerFinished = Notification.Name("nabiz.aiAnswerFinished")
}

/// "Claude answered": a notification when an answer arrives while you're in another app or another chat. One per
/// chat (a newer one replaces it); clicking it opens the chat.
@MainActor
final class AINotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AINotifications()
    private static let prefix = "ai-chat-"

    /// When a notification was last clicked. macOS also sends the app a "reopen" with that click, which would open
    /// Komuta or the panel on top of what the notification is about.
    static var clickedAt: Date?
    static var justClicked: Bool { clickedAt.map { Date().timeIntervalSince($0) < 2 } ?? false }

    static func answered(_ conversation: AIConversation) {
        guard AIChatStore.persists, Prefs.bool(Prefs.aiNotify), let answer = conversation.lastAnswer else { return }
        shared.post(conversation, answer)
    }

    private func post(_ conversation: AIConversation, _ answer: AIMessage) {
        guard Self.hasNotificationCenter else { return }
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        let engine = answer.engine ?? conversation.engine
        if let error = answer.error {
            content.title = L("\(engine.shortName) cevap veremedi", "\(engine.shortName) couldn't answer")
            content.body = conversation.title + " · " + error
        } else {
            content.title = conversation.title
            let plain = answer.text.replacingOccurrences(of: "[#*`>_|]", with: "", options: .regularExpression)
                .split(whereSeparator: \.isNewline).joined(separator: " ")
            content.body = "\(engine.shortName): " + String(plain.prefix(140))
        }
        content.sound = .default
        content.threadIdentifier = "ai-chat"
        let id = Self.prefix + conversation.id.uuidString
        center.removeDeliveredNotifications(withIdentifiers: [id])
        Notifier.deliver(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    /// Opening the chat removes its notification.
    static func clear(_ id: UUID) {
        guard hasNotificationCenter else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [prefix + id.uuidString])
    }

    /// Tests and command-line runs have no app bundle, and the notification centre stops the process without one.
    static var hasNotificationCenter: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        let action = response.actionIdentifier
        let info = response.notification.request.content.userInfo
        let todo = info["note"] as? String, raw = info["raw"] as? String, open = info["open"] as? String
        completionHandler()
        Task { @MainActor in
            Self.clickedAt = Date()
            if let open {
                Notifier.Open.go(open)
                return
            }
            if identifier.hasPrefix(TodoReminders.prefix) {
                var userInfo: [AnyHashable: Any] = [:]
                if let todo, let raw { userInfo = ["note": todo, "raw": raw] }
                TodoReminders.handle(action: action, userInfo: userInfo)
                return
            }
            if identifier.hasPrefix(Self.prefix), let id = UUID(uuidString: String(identifier.dropFirst(Self.prefix.count))),
               let chat = AIChatStore.shared.conversation(id) {
                AIChatWindow.show()
                AIChatWindow.state.select(chat)
            }
            // "<session> needs your permission": brings that Claude Code session's app forward.
            ClaudeSessionStore.shared.show(notification: identifier)
        }
    }
}
