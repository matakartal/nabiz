// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Finding things in the chat window: ⌘F in a chat, ⌘K across chats.
@MainActor
@Suite("AI chat view: search")
struct AIChatViewSearchTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func chat(_ messages: [AIMessage]) -> AIConversation {
        AIConversation(record: .init(id: UUID(), title: "t", messages: messages, engine: .claude, model: "",
                                     created: Date(), updated: Date()))
    }

    @Test func findInChatReadsTurkishLetters() {
        let door = AIMessage(role: .assistant, text: "KAPI açık")
        let light = AIMessage(role: .user, text: "Işık yandı")
        let other = AIMessage(role: .assistant, text: "nothing here")
        let messages = [door, light, other]
        #expect(AIChatState.find("kapı", in: messages) == [door.id])
        #expect(AIChatState.find("isik", in: messages) == [light.id])
        #expect(AIChatState.find("IŞIK", in: messages) == [light.id])
        #expect(AIChatState.find("  ", in: messages).isEmpty)
    }

    @Test func searchSeesAMessageThatChanged() {
        let id = UUID()
        var message = AIMessage(role: .assistant, text: "an apple a day")
        message.id = id
        #expect(AIChatSearch.run("apple", in: [chat([message])], folders: []).count == 1)
        // The same message written again (a new version, an edit): the search reads the new words.
        message.text = "a banana a day"
        let changed = chat([message])
        #expect(AIChatSearch.run("apple", in: [changed], folders: []).isEmpty)
        #expect(AIChatSearch.run("banana", in: [changed], folders: []).count == 1)
    }
}

/// ⌘1…⌘9 go down the sidebar as it's shown: pinned, open folders, then the rest by group; folded parts are skipped.
@MainActor
@Suite("AI chat: sidebar order")
struct AIChatSidebarOrderTests {
    @Test func shortcutsFollowTheSidebar() {
        let folder = UUID()
        let loose = AIConversation(engine: .codex)
        let pinned = AIConversation(engine: .claude)
        pinned.pinned = true
        let filed = AIConversation(engine: .claude)
        filed.folder = folder
        let claude = AIConversation(engine: .claude)
        let chats = [loose, pinned, filed, claude]
        let byAI = AIChatSidebar.order(chats, folders: [folder], grouping: .ai, collapsed: "")
        #expect(byAI.map(\.id) == [pinned.id, filed.id, claude.id, loose.id])
        let folded = AIChatSidebar.order(chats, folders: [folder], grouping: .none, collapsed: "pinned,folder:\(folder)")
        #expect(folded.map(\.id) == [loose.id, claude.id])
    }

    @Test func aPinnedChatInAFolderCountsOnce() {
        let folder = UUID()
        let chat = AIConversation(engine: .claude)
        chat.pinned = true
        chat.folder = folder
        #expect(AIChatSidebar.order([chat], folders: [folder], grouping: .date, collapsed: "").count == 1)
    }
}
