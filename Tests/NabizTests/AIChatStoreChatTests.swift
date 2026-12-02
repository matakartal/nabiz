// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The chat itself: editing, summaries, pictures and long pastes.
@MainActor
@Suite("AI chat store")
struct AIChatStoreChatTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
        AIChatStore.persists = false
    }

    private func chat(_ messages: [AIMessage], summary: String? = nil, at summarized: UUID? = nil) -> AIConversation {
        AIConversation(record: .init(id: UUID(), title: "t", messages: messages, engine: .onDevice, model: "", created: Date(),
                                     updated: Date(), titleEdited: true, summary: summary, summarizedID: summarized))
    }

    @Test func anOpenEditIsSavedWithItsMessages() {
        let first = AIMessage(role: .user, text: "q"), answer = AIMessage(role: .assistant, text: "a")
        let chat = chat([first, answer])
        // Editing the first message leaves the chat empty on screen; quitting now must not lose it.
        let removed = chat.takeBack(first.id)
        #expect(removed?.count == 2 && chat.messages.isEmpty)
        #expect(chat.record.messages.map(\.text) == ["q", "a"])
        chat.endEdit()
        #expect(chat.record.messages.isEmpty)
        // Cancelled instead: back once, never twice.
        let other = self.chat([first, answer])
        let taken = other.takeBack(first.id) ?? []
        #expect(other.putBack(taken))
        #expect(other.record.messages.map(\.text) == ["q", "a"])
    }

    @Test func aSummaryOfEditedMessagesIsDropped() {
        let one = AIMessage(role: .user, text: "one"), answer = AIMessage(role: .assistant, text: "1")
        let two = AIMessage(role: .user, text: "two"), second = AIMessage(role: .assistant, text: "2")
        let chat = chat([one, answer, two, second], summary: "counted to two", at: second.id)
        _ = chat.takeBack(two.id)
        chat.endEdit()
        // "two" was rewritten: its summary mustn't go along any more.
        #expect(chat.summary == nil && chat.summarizedID == nil && chat.preface == nil)
        // A summary that ends before the edit stays.
        let kept = self.chat([one, answer, two, second], summary: "counted to one", at: answer.id)
        _ = kept.takeBack(two.id)
        kept.endEdit()
        #expect(kept.preface?.contains("counted to one") == true)
    }

    @Test func aSummaryWhoseMessageIsGoneIsNotSentTwice() {
        let one = AIMessage(role: .user, text: "one"), answer = AIMessage(role: .assistant, text: "1")
        // The answer it ended at was written again: the whole chat goes, not the summary on top of it.
        let chat = chat([one, AIMessage(role: .assistant, text: "1 again")], summary: "counted to one", at: answer.id)
        #expect(chat.preface == nil)
        #expect(chat.promptMessages.count == 2)
    }

    @Test func aPictureStillInTheChatIsKnown() {
        let first = AIMessage(role: .user, text: "q", images: ["a.jpg"]), answer = AIMessage(role: .assistant, text: "a")
        let chat = chat([first, answer])
        #expect(chat.uses(image: "a.jpg") && !chat.uses(image: "b.jpg"))
        _ = chat.takeBack(first.id)
        #expect(chat.uses(image: "a.jpg"))
    }

    @Test func whetherAChatHasMessagesFollowsItsMessages() {
        let first = AIMessage(role: .user, text: "q")
        let chat = chat([first, AIMessage(role: .assistant, text: "a")])
        #expect(chat.hasMessages && !AIConversation(engine: .onDevice).hasMessages)
        let taken = chat.takeBack(first.id) ?? []
        #expect(!chat.hasMessages)
        chat.putBack(taken)
        #expect(chat.hasMessages)
    }

    @Test func aDeletedChatTakesNoMoreMessages() {
        let chat = chat([AIMessage(role: .user, text: "q"), AIMessage(role: .assistant, text: "a")])
        let side = AIConversation(engine: .onDevice)
        AIChatWindow.state.sideChats[chat.id] = side
        AIChatWindow.state.queued[chat.id] = [AIChatState.Queued(text: "later")]
        AIChatStore.shared.delete(chat)
        // A follow-up still waiting for it (the launcher's) must not write in it and bring it back.
        #expect(!chat.send("later") && chat.messages.count == 2)
        #expect(AIChatWindow.state.sideChats[chat.id] == nil && AIChatWindow.state.queued[chat.id] == nil)
    }

    @Test func onlyARealLongPasteBecomesACard() {
        let long = String(repeating: "line of text\n", count: 200)
        // Pasted: what came in is on the clipboard.
        #expect(AIComposer.longPaste(old: "hi ", new: "hi " + long, copied: long) == long)
        // Put there by the app (a long message taken back to edit, a chat's draft): stays as text.
        #expect(AIComposer.longPaste(old: "", new: long, copied: "something else") == nil)
        #expect(AIComposer.longPaste(old: "", new: long, copied: nil) == nil)
        // Short changes are never cards.
        #expect(AIComposer.longPaste(old: "", new: "short", copied: "short") == nil)
        // Windows line endings on the clipboard still match.
        #expect(AIComposer.longPaste(old: "", new: long, copied: long.replacingOccurrences(of: "\n", with: "\r\n")) == long)
    }
}
