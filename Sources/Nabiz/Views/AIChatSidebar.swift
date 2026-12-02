// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// Your chats: search, then pinned, folders (drop chats on them), and the rest by date, by AI or in one list; the
/// archive at the bottom with how to group. Every section folds; rows show pin, archive and ⋯ on hover, a dot when
/// an answer arrived while you were away, and where a search matched.
struct AIChatSidebar: View {
    @Bindable var state: AIChatState
    @AppStorage("aiGroupBy") private var grouping = AIChatGrouping.date.rawValue
    @AppStorage("aiCollapsed") private var collapsed = ""
    /// While searching, only this AI's chats.
    @State private var engineFilter: AIEngine?
    private let store = AIChatStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SidebarSearchField(text: $state.query, onMove: move, focusTrigger: state.focusSearch) {
                if let hit = visibleHits.first(where: { $0.chat.id == state.selection }) ?? visibleHits.first { state.select(hit.chat) }
            }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.xs)
            NewChatRow(active: state.selection == nil && !searching) { state.query = ""; state.newChat() }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.bottom, Theme.Spacing.xs)
            if searching { engineChips }
            if state.showArchive {
                Button { withAnimation(.easeOut(duration: 0.2)) { state.showArchive = false } } label: {
                    HStack(spacing: Theme.Spacing.xs) {
                        Image(systemName: "chevron.left")
                        Text(L("Arşiv", "Archive")).font(Theme.bodyStrong)
                        Spacer()
                    }
                    .foregroundStyle(Theme.text)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
                .padding(.vertical, Theme.Spacing.xs)
            }
            list
            footer
        }
        .onChange(of: searching) { _, on in if !on { engineFilter = nil } }
    }

    private var searching: Bool { !state.query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var words: [String] { AIChatSearch.words(state.query) }

    /// Every match, in the archive too (or only there while it's open), best first.
    private var hits: [AIChatSearch.Hit] {
        AIChatSearch.run(state.query, in: state.showArchive ? store.archivedChats : store.active + store.archivedChats,
                         folders: store.folders)
    }

    private var visibleHits: [AIChatSearch.Hit] {
        guard let engineFilter else { return hits }
        return hits.filter { $0.chat.engine == engineFilter }
    }

    /// ↑↓ in the search field walk the results without leaving it.
    private func move(_ by: Int) {
        let list = visibleHits
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.chat.id == state.selection }.map { $0 + by } ?? (by > 0 ? 0 : list.count - 1)
        state.selection = list[min(max(index, 0), list.count - 1)].chat.id
    }

    /// Narrow the results to one AI, shown when they come from more than one.
    @ViewBuilder private var engineChips: some View {
        let engines = AIEngine.order.filter { engine in hits.contains { $0.chat.engine == engine } }
        if engines.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Spacing.xs) {
                    chip(nil, L("Tümü", "All"))
                    ForEach(engines) { chip($0, $0.title) }
                }
                .padding(.horizontal, Theme.sidebarInset)
            }
            .scrollIndicators(.never)
            .padding(.bottom, Theme.Spacing.xs)
        }
    }

    private func chip(_ engine: AIEngine?, _ title: String) -> some View {
        let on = engineFilter == engine
        return Button { withAnimation(.easeOut(duration: 0.15)) { engineFilter = engine } } label: {
            HStack(spacing: 4) {
                if let engine { AIBrandMark(engine: engine, size: 10) }
                Text(verbatim: title).lineLimit(1)
            }
            .fixedSize()
            .font(Theme.small)
            .foregroundStyle(on ? Theme.text : Theme.textMuted)
            .padding(.horizontal, Theme.Spacing.s).frame(height: 22)
            .background(on ? Theme.hover : .clear, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.hairline, lineWidth: on ? 0 : 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func expanded(_ key: String) -> Binding<Bool> {
        Binding(get: { !collapsed.split(separator: ",").contains { $0 == key } }, set: { open in
            var keys = collapsed.split(separator: ",").map(String.init).filter { $0 != key }
            if !open { keys.append(key) }
            collapsed = keys.joined(separator: ",")
        })
    }

    @ViewBuilder private var list: some View {
        let found = searching ? visibleHits : []
        let pool = searching ? found.map(\.chat) : (state.showArchive ? store.archivedChats : store.active)
        if pool.isEmpty && (searching || state.showArchive || store.folders.isEmpty) {
            Text(searching ? L("“\(state.query.trimmingCharacters(in: .whitespaces))” için sonuç yok. Başlıklarda, klasör adlarında ve mesajlarda aranır.",
                               "No results for “\(state.query.trimmingCharacters(in: .whitespaces))”. Titles, folder names and messages are searched.")
                 : state.showArchive ? L("Arşiv boş.", "The archive is empty.")
                 : L("Sohbetlerin burada görünür.", "Your chats show up here."))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
                .padding(.top, Theme.Spacing.s)
            Spacer()
        } else {
            List(selection: $state.selection) {
                if searching {
                    Section {
                        ForEach(found, id: \.chat.id) { row($0.chat, hit: $0) }
                    } header: {
                        header(L("\(found.count) sonuç", "\(found.count) results"))
                    }
                } else if state.showArchive {
                    Section { ForEach(pool) { row($0) } }
                } else {
                    let pinned = pool.filter(\.pinned)
                    if !pinned.isEmpty {
                        Section(isExpanded: expanded("pinned")) { ForEach(pinned) { row($0) } } header: { header(L("Sabitlenenler", "Pinned")) }
                    }
                    Section(isExpanded: expanded("folders")) {
                        ForEach(store.folders) { folder in
                            AIFolderGroup(folder: folder, state: state, expanded: expanded("folder:\(folder.id)"))
                        }
                        NewFolderRow { state.newFolder() }
                    } header: {
                        header(L("Klasörler", "Folders"))
                    }
                    groups(pool.filter { !$0.pinned && $0.folder == nil })
                }
            }
            .listStyle(.sidebar)
            .scrollIndicators(.never)
            .scrollContentBackground(.hidden)
            .onDeleteCommand { if let chat = state.conversation { state.archive(chat) } }
            .onKeyPress(.return) {
                guard state.renaming == nil, let id = state.selection else { return .ignored }
                state.renaming = id
                return .handled
            }
            .animation(.easeOut(duration: 0.2), value: pool.map(\.id))
        }
    }

    /// The chats in the order the sidebar lists them, leaving out folded sections and closed folders (each chat once).
    /// Pure, so ⌘1…⌘9 and the list can't disagree.
    static func order(_ active: [AIConversation], folders: [UUID], grouping: AIChatGrouping, collapsed: String) -> [AIConversation] {
        let folded = Set(collapsed.split(separator: ",").map(String.init))
        var list: [AIConversation] = []
        if !folded.contains("pinned") { list += active.filter(\.pinned) }
        if !folded.contains("folders") {
            for folder in folders where !folded.contains("folder:\(folder)") { list += active.filter { $0.folder == folder } }
        }
        let rest = active.filter { !$0.pinned && $0.folder == nil }
        switch grouping {
        case .date:
            let order = rest.map { AIChatStore.group($0.updated) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            for group in order where !folded.contains("date:\(group)") { list += rest.filter { AIChatStore.group($0.updated) == group } }
        case .ai:
            for engine in AIEngine.order where !folded.contains("ai:\(engine.rawValue)") { list += rest.filter { $0.engine == engine } }
        case .none:
            if !folded.contains("all") { list += rest }
        }
        var seen = Set<UUID>()
        return list.filter { seen.insert($0.id).inserted }
    }

    @ViewBuilder private func groups(_ chats: [AIConversation]) -> some View {
        switch AIChatGrouping(rawValue: grouping) ?? .date {
        case .date:
            let order = chats.map { AIChatStore.group($0.updated) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            ForEach(order, id: \.self) { group in
                Section(isExpanded: expanded("date:\(group)")) {
                    ForEach(chats.filter { AIChatStore.group($0.updated) == group }) { row($0) }
                } header: { header(group) }
            }
        case .ai:
            ForEach(AIEngine.order.filter { engine in chats.contains { $0.engine == engine } }) { engine in
                Section(isExpanded: expanded("ai:\(engine.rawValue)")) {
                    ForEach(chats.filter { $0.engine == engine }) { row($0) }
                } header: {
                    HStack(spacing: 6) {
                        AIBrandMark(engine: engine, size: 11)
                        header(engine.title)
                    }
                }
            }
        case .none:
            Section(isExpanded: expanded("all")) { ForEach(chats) { row($0) } } header: { header(L("Sohbetler", "Chats")) }
        }
    }

    private func header(_ title: String) -> some View {
        Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
    }

    private func row(_ chat: AIConversation, hit: AIChatSearch.Hit? = nil) -> some View {
        AIChatRow(conversation: chat, state: state, words: hit == nil ? [] : words, hit: hit)
            .tag(chat.id)
            .draggable(chat.id.uuidString)
            .contextMenu { AIChatActions(conversation: chat, state: state) }
    }

    /// Archive, and how the list is grouped.
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Spacing.xs) {
                let count = store.archivedChats.count
                Button { withAnimation(.easeOut(duration: 0.2)) { state.showArchive.toggle() } } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: state.showArchive ? "tray.full" : "archivebox")
                        Text(state.showArchive ? L("Sohbetlere dön", "Back to chats") : L("Arşiv", "Archive")).lineLimit(1)
                        if count > 0 && !state.showArchive {
                            Text(verbatim: "\(count)").monospacedDigit().fixedSize()
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Theme.track, in: Capsule())
                        }
                    }
                    .font(Theme.body)
                    .foregroundStyle(Theme.textMuted)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Menu {
                    Section(L("Grupla", "Group")) {
                        ForEach(AIChatGrouping.allCases) { option in
                            Toggle(option.title, isOn: Binding(get: { grouping == option.rawValue }, set: { _ in
                                withAnimation(.easeOut(duration: 0.2)) { grouping = option.rawValue }
                            }))
                        }
                    }
                    Divider()
                    Button(L("Yeni klasör", "New folder"), systemImage: "folder.badge.plus") { state.newFolder() }
                    Button(L("Tüm bölümleri aç", "Expand all sections"), systemImage: "rectangle.expand.vertical") { collapsed = "" }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(Theme.textMuted)
                .fixedSize()
                .help(L("Gruplama ve klasörler", "Grouping and folders"))
            }
            .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
            .frame(height: Theme.sidebarFooter)
        }
    }
}

/// The sidebar's grid: every row puts its icon in the same 16 pt column and its text in the same column after it;
/// chats inside a folder move one step in, so their icons sit under the folder's name.
enum SidebarGrid {
    static let icon: CGFloat = 16
    static let gap: CGFloat = 8
    static let row: CGFloat = 26
    static var indent: CGFloat { icon + gap }
    /// The column at the row's end for a pin, a dot, a count or a chevron, so they all centre on one line.
    static let trailing: CGFloat = 14
}

/// A folder in the sidebar, on the same grid as the chats: its icon, its name, how many chats; click to open or
/// close. On hover a chevron shows where it opens, plus a new chat inside it and its menu. Takes dropped chats.
struct AIFolderGroup: View {
    let folder: AIFolder
    @Bindable var state: AIChatState
    @Binding var expanded: Bool
    @State private var hovering = false
    @State private var targeted = false
    @State private var name = ""
    private let store = AIChatStore.shared

    var body: some View {
        let chats = store.chats(in: folder.id)
        header(chats.count)
            .selectionDisabled()
            .contextMenu { actions }
            .dropDestination(for: String.self) { items, _ in
                let moved = items.compactMap(UUID.init(uuidString:)).compactMap(store.conversation)
                withAnimation(.easeOut(duration: 0.2)) {
                    moved.forEach { store.move($0, to: folder.id) }
                    expanded = true
                }
                return !moved.isEmpty
            } isTargeted: { targeted = $0 }
        if expanded {
            ForEach(chats) { chat in
                AIChatRow(conversation: chat, state: state)
                    .padding(.leading, SidebarGrid.indent)
                    .tag(chat.id)
                    .draggable(chat.id.uuidString)
                    .contextMenu { AIChatActions(conversation: chat, state: state) }
            }
            if chats.isEmpty {
                Text(L("Sohbetleri buraya sürükle", "Drag chats here"))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .padding(.leading, SidebarGrid.indent)
                    .frame(height: SidebarGrid.row)
                    .selectionDisabled()
            }
        }
    }

    private func header(_ count: Int) -> some View {
        HStack(spacing: SidebarGrid.gap) {
            Image(systemName: targeted || expanded ? "folder.fill" : "folder")
                .font(Theme.body)
                .foregroundStyle(targeted ? Theme.accent : Theme.textMuted)
                .frame(width: SidebarGrid.icon, height: SidebarGrid.icon)
            if state.renamingFolder == folder.id {
                InlineRenameField(text: $name, commit: commit, cancel: { state.renamingFolder = nil })
                    .framed()
                    .onAppear { name = folder.name }
            } else {
                Text(verbatim: folder.name).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
            }
            Spacer(minLength: 0)
            if state.renamingFolder != folder.id {
                if hovering {
                    HStack(spacing: 2) {
                        RowButton(symbol: "square.and.pencil", help: L("Bu klasörde yeni sohbet", "New chat in this folder")) {
                            state.newChat(in: folder.id)
                        }
                        Menu { actions } label: { Image(systemName: "ellipsis").font(Theme.small.weight(.semibold)) }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .tint(Theme.textMuted)
                            .fixedSize()
                            .frame(width: 22, height: 22)
                    }
                    .transition(.opacity)
                }
                Image(systemName: "chevron.right")
                    .font(Theme.small.weight(.semibold))
                    .foregroundStyle(Theme.textMuted)
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .frame(width: SidebarGrid.trailing)
                    .opacity(hovering ? 1 : 0)
                    .overlay {
                        if !hovering && count > 0 {
                            Text(verbatim: "\(count)").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted).fixedSize()
                        }
                    }
            }
        }
        .frame(height: SidebarGrid.row)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { expanded.toggle() } }
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
    }

    @ViewBuilder private var actions: some View {
        Button(L("Bu klasörde yeni sohbet", "New chat in this folder"), systemImage: "square.and.pencil") { state.newChat(in: folder.id) }
        Button(L("Yeniden adlandır", "Rename"), systemImage: "pencil") { state.renamingFolder = folder.id }
        Button(L("Talimatlar…", "Instructions…"), systemImage: "text.badge.star") { state.instructionsFolder = folder }
        Divider()
        Button(L("Klasörü sil…", "Delete folder…"), systemImage: "trash", role: .destructive) { state.pendingFolderDelete = folder }
    }

    private func commit() {
        guard state.renamingFolder == folder.id else { return }
        store.renameFolder(folder.id, name)
        state.renamingFolder = nil
    }
}

/// How the AI should answer in a folder's chats, written from the folder's menu.
struct FolderInstructionsSheet: View {
    let folder: AIFolder
    let close: () -> Void
    @State private var text = ""
    /// The linked project's folder; "" for none.
    @State private var project = ""
    private let projects = ProjectStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(L("\(folder.name) için talimatlar", "Instructions for \(folder.name)")).font(Theme.title)
            Text(L("Bu klasördeki her sohbette AI'a söylenir: konu, dil, üslup, uzunluk.",
                   "Told to the AI in every chat in this folder: the topic, language, tone, length."))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
            TextEditor(text: $text)
                .font(Theme.body)
                .scrollContentBackground(.hidden)
                .padding(Theme.Spacing.xs)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .frame(minHeight: 140)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Picker(L("Proje", "Project"), selection: $project) {
                    Text(L("Yok", "None")).tag("")
                    // The linked one stays listed even if it's no longer among the projects found.
                    if !project.isEmpty, !projects.recent.contains(where: { $0.path == project }) {
                        Text(verbatim: (project as NSString).lastPathComponent).tag(project)
                    }
                    ForEach(projects.recent) { item in
                        Text(verbatim: item.displayName).tag(item.path)
                    }
                }
                Text(L("Projenin adı ve README'sinin başı bu klasördeki sohbetlerde AI'a arka plan olarak gider.",
                       "The project's name and the start of its README go to the AI as background in this folder's chats."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L("Vazgeç", "Cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(L("Kaydet", "Save")) {
                    AIChatStore.shared.setInstructions(folder.id, text)
                    AIChatStore.shared.setProject(folder.id, project)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: 440)
        .onAppear {
            let saved = AIChatStore.shared.folders.first { $0.id == folder.id }
            text = saved?.instructions ?? ""
            project = saved?.project ?? ""
            projects.refresh()
        }
    }
}

/// "New chat" under the search, as in the AI apps: a pencil in the icon column, the words in the text column, ⌘N on
/// hover; lit while the new chat is the one open.
struct NewChatRow: View {
    let active: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarGrid.gap) {
                Image(systemName: "square.and.pencil")
                    .font(Theme.body)
                    .frame(width: SidebarGrid.icon, height: SidebarGrid.icon)
                Text(L("Yeni sohbet", "New chat")).font(Theme.body)
                Spacer(minLength: 0)
                Text(verbatim: "⌘N").font(Theme.small).foregroundStyle(Theme.textMuted).opacity(hovering ? 1 : 0)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, Theme.Spacing.s)
            .frame(height: SidebarGrid.row + 2)
            .background(hovering || active ? Theme.hover : .clear,
                        in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Yeni sohbet (⌘N)", "New chat (⌘N)"))
        .onHover { hovering = $0 }
    }
}

/// "Add folder" at the end of the folders, on the same grid as a folder row: a plus in the icon column, the words in
/// the text column, muted until hovered.
struct NewFolderRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarGrid.gap) {
                Image(systemName: "folder.badge.plus")
                    .font(Theme.body)
                    .frame(width: SidebarGrid.icon, height: SidebarGrid.icon)
                Text(L("Klasör ekle", "Add folder")).font(Theme.body)
                Spacer(minLength: 0)
                Text(verbatim: "⇧⌘N").font(Theme.small).opacity(hovering ? 1 : 0)
            }
            .foregroundStyle(hovering ? Theme.text : Theme.textMuted)
            .frame(height: SidebarGrid.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .selectionDisabled()
        .onHover { hovering = $0 }
    }
}

/// Pin, rename, move to a folder, copy, archive and delete: the same in the row's ⋯ menu, its right-click menu and
/// the title bar.
struct AIChatActions: View {
    let conversation: AIConversation
    let state: AIChatState
    private let store = AIChatStore.shared

    var body: some View {
        if !conversation.archived {
            Button(conversation.pinned ? L("Sabitlemeyi kaldır", "Unpin") : L("Sabitle", "Pin"),
                   systemImage: conversation.pinned ? "pin.slash" : "pin") {
                withAnimation(.easeOut(duration: 0.2)) { store.setPinned(conversation, !conversation.pinned) }
            }
        }
        Button(L("Yeniden adlandır", "Rename"), systemImage: "pencil") {
            state.selection = conversation.id
            state.renaming = conversation.id
        }
        if conversation.promptMessages.count >= 2 {
            Button(L("Özetle ve sürdür", "Summarize and continue"), systemImage: "rectangle.compress.vertical") {
                Task { await conversation.compact() }
            }
            .disabled(conversation.isRunning || conversation.compacting)
        }
        Menu {
            ForEach(store.folders) { folder in
                Toggle(isOn: Binding(get: { conversation.folder == folder.id }, set: { _ in
                    withAnimation(.easeOut(duration: 0.2)) { store.move(conversation, to: folder.id) }
                })) { Label(folder.name, systemImage: "folder") }
            }
            if !store.folders.isEmpty { Divider() }
            Button(L("Yeni klasör…", "New folder…"), systemImage: "folder.badge.plus") { state.newFolder(moving: conversation) }
            if conversation.folder != nil {
                Button(L("Klasörden çıkar", "Remove from folder"), systemImage: "folder.badge.minus") {
                    withAnimation(.easeOut(duration: 0.2)) { store.move(conversation, to: nil) }
                }
            }
        } label: {
            Label(L("Klasöre taşı", "Move to folder"), systemImage: "folder")
        }
        Button(L("Markdown olarak kopyala", "Copy as Markdown"), systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(AIChatState.markdown(conversation), forType: .string)
        }
        Divider()
        Button(conversation.archived ? L("Arşivden çıkar", "Unarchive") : L("Arşivle", "Archive"),
               systemImage: conversation.archived ? "tray.and.arrow.up" : "archivebox") {
            state.archive(conversation)
        }
        Button(L("Sil…", "Delete…"), systemImage: "trash", role: .destructive) { state.pendingDelete = conversation }
    }
}

/// A chat in the sidebar: its AI's mark (moving while it answers), the title (and where a search matched), a dot
/// for a new answer, and on hover pin, archive and ⋯. Hover for the last words of the chat.
struct AIChatRow: View {
    let conversation: AIConversation
    @Bindable var state: AIChatState
    /// The search words to mark, and where the search hit this chat.
    var words: [String] = []
    var hit: AIChatSearch.Hit?
    @State private var hovering = false
    @State private var name = ""
    @FocusState private var editing: Bool
    private let store = AIChatStore.shared

    var body: some View {
        HStack(spacing: SidebarGrid.gap) {
            AIBrandMark(engine: conversation.engine, size: 14, animating: conversation.isRunning)
                .frame(width: SidebarGrid.icon, height: SidebarGrid.icon)
            VStack(alignment: .leading, spacing: 1) {
                if state.renaming == conversation.id {
                    InlineRenameField(text: $name, commit: commit, cancel: { state.renaming = nil })
                        .framed()
                        .onAppear { name = conversation.title }
                } else {
                    Text(AIChatSearch.highlighted(conversation.title, words, strong: Theme.bodyStrong))
                        .lineLimit(1).font(conversation.unread ? Theme.bodyStrong : Theme.body)
                        .foregroundStyle(conversation.archived ? Theme.textMuted : Theme.text)
                }
                if let hit {
                    if let snippet = hit.snippet {
                        Text(AIChatSearch.highlighted(snippet, words, strong: Theme.small.weight(.semibold)))
                            .font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(2) // nabiz-ui: ignore a search snippet in the window sidebar, not a panel row
                    }
                    Text(verbatim: AIChatSearch.detail(hit))
                        .font(Theme.small).foregroundStyle(Theme.textMuted.opacity(0.8)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if hovering && state.renaming != conversation.id {
                HStack(spacing: 2) {
                    if !conversation.archived {
                        RowButton(symbol: conversation.pinned ? "pin.slash" : "pin",
                                  help: conversation.pinned ? L("Sabitlemeyi kaldır", "Unpin") : L("Sabitle", "Pin")) {
                            withAnimation(.easeOut(duration: 0.2)) { store.setPinned(conversation, !conversation.pinned) }
                        }
                    }
                    RowButton(symbol: conversation.archived ? "tray.and.arrow.up" : "archivebox",
                              help: conversation.archived ? L("Arşivden çıkar", "Unarchive") : L("Arşivle (⌫)", "Archive (⌫)")) {
                        state.archive(conversation)
                    }
                    Menu {
                        AIChatActions(conversation: conversation, state: state)
                    } label: {
                        Image(systemName: "ellipsis").font(Theme.small.weight(.semibold))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .tint(Theme.textMuted)
                    .fixedSize()
                    .frame(width: 22, height: 22)
                    .help(L("Daha fazla", "More"))
                }
                .transition(.opacity)
            } else if !conversation.isRunning, conversation.lastAnswer?.error != nil, conversation.messages.last?.role == .assistant {
                Image(systemName: "exclamationmark.circle.fill").font(Theme.small).foregroundStyle(Theme.danger)
                    .frame(width: SidebarGrid.trailing)
                    .help(conversation.lastAnswer?.error ?? "")
            } else if conversation.unread {
                Circle().fill(conversation.engine.brand.multicolor ? AnyShapeStyle(conversation.engine.brand.gradient) : AnyShapeStyle(Theme.accent))
                    .frame(width: 7, height: 7)
                    .frame(width: SidebarGrid.trailing)
                    .help(L("Yeni cevap", "New answer"))
            } else if conversation.pinned && state.renaming != conversation.id {
                Image(systemName: "pin.fill").font(Theme.small).foregroundStyle(Theme.textMuted)
                    .frame(width: SidebarGrid.trailing)
            }
        }
        .frame(minHeight: SidebarGrid.row)
        .contentShape(Rectangle())
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
        .help(conversation.preview + "\n" + conversation.updated.formatted(.relative(presentation: .named).locale(Format.locale)))
    }

    private func commit() {
        guard state.renaming == conversation.id else { return }
        conversation.rename(name)
        state.renaming = nil
    }
}

struct RowButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Theme.small.weight(.medium))
                .foregroundStyle(hovering ? Theme.text : Theme.textMuted)
                .frame(width: 22, height: 22)
                .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}
