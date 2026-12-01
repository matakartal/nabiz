// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Reading, a page of Komuta: a column of its own (search, today's reading, the quote of the day, then the book's
/// chapters) and the page beside it in the chat's column, type and spacing. A verse of the day opens with the verses
/// around it; a chapter at its highlighted verses; today's reading ends with Done.
@MainActor
enum ReaderWindow {
    enum Content: Equatable {
        case quote(Quote)
        case chapter(BookID.Family, Int, highlight: ClosedRange<Int>?)
        case today(BookID.Family)
        /// Everything you marked and noted in a book.
        case notes(BookID.Family)
    }

    static let state = ReaderState()

    /// Opens Komuta on its reading page, at `content`.
    static func show(_ content: Content) {
        state.go(content)
        KomutaWindow.show(.reading)
    }
}

/// What the window shows, with back and forward like the chat.
@MainActor
@Observable
final class ReaderState {
    private(set) var content: ReaderWindow.Content = .today(.quran)
    private var back: [ReaderWindow.Content] = []
    private var forward: [ReaderWindow.Content] = []
    var query = ""
    /// Something was opened on purpose; until then Komuta starts on today's reading of the plan you have.
    private(set) var visited = false
    /// Goes up each time the place you left off moves, so the sidebar's row follows your reading.
    private(set) var placeRevision = 0
    /// What is selected on the page, for the bar under it.
    var selection: ReaderSelection?
    /// A note being written or edited.
    var editing: ReaderNoteEdit?
    /// The verse at the top of the page as you read, where reading aloud starts.
    var top: ReaderVerse?
    /// Goes up when the bar asks the page to read aloud.
    private(set) var listenRequest = 0

    func listen() { listenRequest += 1 }

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func go(_ next: ReaderWindow.Content) {
        visited = true
        guard next != content else { return }
        selection = nil
        top = nil
        ReaderSpeech.shared.stop()
        back.append(content)
        forward = []
        content = next
    }

    /// Remembers where you are in a book as you read it.
    func remember(_ family: BookID.Family, chapter: Int, verse: Int, in book: Book) {
        ReaderPlace.remember(family, chapter: chapter, verse: verse, in: book)
        placeRevision += 1
    }

    func goBack() {
        guard let previous = back.popLast() else { return }
        ReaderSpeech.shared.stop()
        forward.append(content)
        content = previous
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        ReaderSpeech.shared.stop()
        back.append(content)
        content = next
    }
}

/// The reading page inside Komuta: the reader's own column, a hairline, and the page. Komuta's sidebar and bar stay
/// around it; the bar shows `ReaderBar`.
struct ReaderContent: View {
    let state: ReaderState
    @AppStorage(Prefs.readingOriginal) private var showOriginal = false
    @AppStorage(Prefs.readingTextSize) private var textSize = 2
    @AppStorage(Prefs.language) private var language = "system"
    @AppStorage("panelStyle") private var style = "material"
    @AppStorage(Prefs.readingFocus) private var focus = false
    private let books = BookStore.shared
    private let reading = ReadingStore.shared
    private let chat = ReaderChat.shared

    var body: some View {
        let family = Self.family(state)
        GeometryReader { geometry in
            // The AI takes a third of the room; with little room the reader's own column steps aside for it, so the
            // page never gets too narrow to read and nothing is pushed out of the window.
            let chatWidth = min(560, max(420, geometry.size.width * 0.4))
            let column = !focus && geometry.size.width - (chat.open ? chatWidth : 0) - Theme.readerColumn >= 420
            HStack(spacing: 0) {
                if column {
                    ReaderSidebar(state: state, family: family)
                        .frame(width: Theme.readerColumn)
                        .background(style == "opaque" ? Theme.track : Theme.track.opacity(0.6))
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                }
                ReaderPage(state: state, family: family)
                    .frame(minWidth: 0, maxWidth: .infinity)
                if chat.open {
                    // The AI on the right, beside the page and never over it.
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                    ReaderChatPanel(chat: chat).frame(width: chatWidth).clipped()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .animation(.easeOut(duration: 0.2), value: chat.open)
        .onDisappear { ReaderSpeech.shared.stop() }
        .sheet(item: Binding(get: { state.editing }, set: { state.editing = $0 })) { edit in
            ReaderNoteSheet(edit: edit) { state.editing = nil }
        }
        .task(id: loadKey) { await load() }
        .background {
            Group {
                Button("") { textSize = min(textSize + 1, 5) }.keyboardShortcut("+", modifiers: .command)
                Button("") { textSize = min(textSize + 1, 5) }.keyboardShortcut("=", modifiers: .command)
                Button("") { textSize = max(textSize - 1, 0) }.keyboardShortcut("-", modifiers: .command)
                Button("") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("") { step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
            }
            .hidden()
        }
    }

    /// The book this content reads from (the Quran, the Tevrat or the İncil); otherwise the plan's.
    static func family(_ state: ReaderState) -> BookID.Family? {
        switch state.content {
        case .quote(let quote): quote.ref?.family ?? ReadingStore.shared.plan?.book
        case .chapter(let family, _, _): family
        case .today(let family): family
        case .notes(let family): family
        }
    }

    private var loadKey: String {
        let family = Self.family(state)
        return "\(family?.rawValue ?? "")|\(family?.reading.rawValue ?? "")|\(books.states.description)|\(showOriginal)|\(language)|\(reading.plans.map(\.done))"
    }

    private func load() async {
        if let family = Self.family(state) {
            _ = await books.load(family)
            if showOriginal, let source = family.original, books.isInstalled(source) { _ = await books.load(source) }
        }
        await reading.refresh()
    }

    private func step(_ offset: Int) {
        guard case .chapter(let id, let index, _) = state.content, let book = books.cached(id) as Book?,
              book.chapters.indices.contains(index + offset) else { return }
        state.go(.chapter(id, index + offset, highlight: nil))
    }
}

/// Komuta's bar on the reading page: where you are, and the Arabic, the text size and more.
struct ReaderBar: View {
    let state: ReaderState
    @AppStorage(Prefs.readingOriginal) private var showOriginal = false
    @AppStorage(Prefs.readingTextSize) private var textSize = 2

    var body: some View {
        ReaderTitleBar(state: state, family: ReaderContent.family(state), textSize: $textSize, showOriginal: $showOriginal)
    }
}

// MARK: - Title bar

/// "Kur'an-ı Kerim / Bakara" like the chat's "Folder / Title", and on the right the Arabic, the text size and more.
private struct ReaderTitleBar: View {
    let state: ReaderState
    let family: BookID.Family?
    @Binding var textSize: Int
    @Binding var showOriginal: Bool
    @AppStorage(Prefs.readingFont) private var font = "system"
    @AppStorage(Prefs.readingRoomy) private var roomy = false
    @AppStorage(Prefs.readingFocus) private var focus = false
    @AppStorage(Prefs.readingSpeechRate) private var rate = 1
    @AppStorage(Prefs.readingSpeakArabic) private var speakArabic = false
    @AppStorage("komutaSidebarVisible") private var komutaSidebar = true
    private let books = BookStore.shared
    private let reading = ReadingStore.shared
    private let speech = ReaderSpeech.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            switch state.content {
            case .chapter(let id, let index, _):
                if let book = books.cached(id), book.chapters.indices.contains(index) {
                    Label(id.title, systemImage: "book.closed")
                        .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                    Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                    Text(verbatim: book.chapters[index].name).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                    if let percent = progress(book, index) {
                        Text(verbatim: "%\(percent)").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                            .help(L("Bu bölümde ne kadar ilerledin", "How far you are in this chapter"))
                    }
                }
            case .today(let family):
                Label(L("Bugünkü okuma", "Today's reading"), systemImage: "book.pages")
                    .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                Text(verbatim: family.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
            case .quote:
                Text(L("Günün sözü", "Quote of the day")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            case .notes(let family):
                Label(L("Notlarım", "My notes"), systemImage: "highlighter")
                    .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                Text(verbatim: family.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack(spacing: BarButton.spacing) {
                if speech.speaking {
                    BarButton(symbol: speech.paused ? "play.fill" : "pause.fill",
                              help: speech.paused ? L("Okumaya devam et", "Go on reading") : L("Duraklat", "Pause")) {
                        speech.pauseOrResume()
                    }
                    BarButton(symbol: "stop.fill", help: L("Sesli okumayı durdur", "Stop reading aloud")) { speech.stop() }
                }
                BarMenu(symbol: "speaker.wave.2", help: L("Sesli oku", "Read aloud")) {
                    Button(speech.speaking ? L("Baştan oku", "Read from the top") : L("Kaldığın yerden sesli oku", "Read aloud from here"),
                           systemImage: "play") { state.listen() }
                    Divider()
                    Picker(L("Hız", "Speed"), selection: $rate) {
                        ForEach(ReaderSpeech.rates.indices, id: \.self) { Text(verbatim: ReaderSpeech.rates[$0].title).tag($0) }
                    }
                    if family == .quran {
                        Toggle(L("Arapçasını da oku", "Read the Arabic too"), isOn: $speakArabic)
                    }
                }
                BarButton(symbol: focus ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                          help: focus ? L("Odaktan çık", "Leave focus") : L("Odak: yalnız sayfa", "Focus: just the page"), active: focus) {
                    // At once: sliding the columns away would rewrap the whole page on every frame.
                    focus.toggle()
                    komutaSidebar = !focus
                }
                BarButton(symbol: "sparkles", help: L("AI ile konuş", "Talk with AI"), active: ReaderChat.shared.open) {
                    ReaderChat.shared.toggle()
                }
                if let original = family?.original, books.isInstalled(original) {
                    BarButton(symbol: "character.book.closed.ar", help: L("Arapça aslı", "The Arabic"), active: showOriginal) {
                        showOriginal.toggle()
                    }
                }
                BarMenu(symbol: "textformat.size", help: L("Yazı boyutu", "Text size")) {
                    Button(L("Büyüt", "Larger"), systemImage: "plus.magnifyingglass") { textSize = min(textSize + 1, 5) }
                        .keyboardShortcut("+", modifiers: .command)
                        .disabled(textSize >= 5)
                    Button(L("Küçült", "Smaller"), systemImage: "minus.magnifyingglass") { textSize = max(textSize - 1, 0) }
                        .keyboardShortcut("-", modifiers: .command)
                        .disabled(textSize <= 0)
                    Button(L("Normal boyut", "Actual size"), systemImage: "textformat.size") { textSize = 2 }
                        .disabled(textSize == 2)
                    Divider()
                    Picker(L("Yazı tipi", "Typeface"), selection: $font) {
                        Text(L("Uygulamanınki", "The app's")).tag("system")
                        Text(L("Kitap (serif)", "Book (serif)")).tag("serif")
                    }
                    Toggle(L("Geniş satır aralığı", "Roomy lines"), isOn: $roomy)
                }
                BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) {
                    if case .quote(let quote) = state.content, let link = quote.link {
                        Button(L("Tarayıcıda aç", "Open in browser"), systemImage: "safari") { NSWorkspace.shared.open(link) }
                    }
                    if let family, books.isInstalled(family.reading) {
                        if let plan = reading.plan(family), !plan.finished {
                            Button(L("\(family.title): bugünkü okuma", "\(family.title): today's reading"), systemImage: "book.pages") {
                                state.go(.today(family))
                            }
                        } else {
                            Menu(L("\(family.title) için okuma planı başlat", "Start a reading plan for \(family.title)")) {
                                ForEach(ReadingStore.lengths, id: \.self) { days in
                                    Button(L("\(days) günde", "In \(days) days")) {
                                        reading.start(family, days: days)
                                        state.go(.today(family))
                                    }
                                }
                            }
                        }
                        Divider()
                    }
                    Button(L("Kitaplar ve okuma planı…", "Books and reading plan…"), systemImage: "books.vertical") {
                        KomutaSheets.shared.books = true
                    }
                }
            }
        }
    }
}

extension ReaderTitleBar {
    /// How far into a chapter you are, from where you left off in it.
    fileprivate func progress(_ book: Book, _ index: Int) -> Int? {
        _ = state.placeRevision
        guard let family, let place = ReaderPlace.place(family, in: book), place.chapter == index,
              let last = book.chapters[index].verses.last?.n, last > 1 else { return nil }
        return min(100, max(0, Int((Double(place.verse - 1) / Double(last - 1) * 100).rounded())))
    }
}

// MARK: - Sidebar

/// Laid out like Settings' sidebar: the search, then one list with small headings, each row a 22 pt icon column and
/// the name after it. Today's reading and the quote of the day first, then the book's chapters; at the bottom, which
/// book.
private struct ReaderSidebar: View {
    let state: ReaderState
    let family: BookID.Family?
    @AppStorage(Prefs.quoteSources) private var sources = "world"
    @AppStorage("readerCollapsed") private var collapsed = ""
    private let books = BookStore.shared
    private let reading = ReadingStore.shared

    /// What a sidebar row opens.
    enum Row: Hashable {
        case today(BookID.Family), quote, place, notes, mark(UUID), bookmark(UUID), goTo(Int, Int), chapter(Int), verse(Int, Int)
    }

    /// Verses matching the search in the open book, found off the main thread a moment after typing stops.
    @State private var verseHits: [VerseHit] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SidebarSearchField(text: Binding(get: { state.query }, set: { state.query = $0 })) {
                if let family, let book, let place = ReaderGoTo.find(state.query, in: book) {
                    state.go(.chapter(family, place.chapter, highlight: place.verse...place.verse))
                } else if let first = matches.first, let family {
                    state.go(.chapter(family, first, highlight: nil))
                }
            }
            .padding(.horizontal, Theme.sidebarInset)
            .padding(.top, Theme.Spacing.s)
            .padding(.bottom, Theme.Spacing.s)
            list
            footer
        }
    }

    private var book: Book? { family.flatMap { books.cached($0) } }

    private var searching: Bool { !state.query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Chapters whose name matches the search, without accents, by word beginnings.
    private var matches: [Int] {
        guard let book else { return [] }
        let words = Fuzzy.fold(state.query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return book.chapters.indices.filter { index in
            let name = Fuzzy.fold(book.chapters[index].name)
            return words.allSatisfy { word in name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0.hasPrefix(word) } }
        }
    }

    private var selected: Row? {
        switch state.content {
        case .today(let family): .today(family)
        case .quote: .quote
        case .notes: .notes
        case .chapter(let id, let index, _): id == family ? .chapter(index) : nil
        }
    }

    private func open(_ row: Row?) {
        switch row {
        case .today(let family): state.go(.today(family))
        case .quote: if let quote = DailyQuote.today(sources) { state.go(.quote(quote)) }
        case .place: if let family, let place { state.go(.chapter(family, place.chapter, highlight: nil)) }
        case .notes: if let family { state.go(.notes(family)) }
        case .bookmark(let id):
            if let family, let book, let place = ReadingMarkStore.shared.bookmarks.first(where: { $0.id == id })?.placed(in: book) {
                state.go(.chapter(family, place.chapter, highlight: place.verse...place.verse))
            }
        case .goTo(let chapter, let verse): if let family { state.go(.chapter(family, chapter, highlight: verse...verse)) }
        case .mark(let id):
            if let family, let book, let placed = ReadingMarkStore.shared.mark(id)?.placed(in: book, reading: family.reading) {
                state.go(.chapter(family, placed.start.chapter, highlight: placed.start.verse...max(placed.start.verse, placed.start.chapter == placed.end.chapter ? placed.end.verse : placed.start.verse)))
            }
        case .chapter(let index): if let family { state.go(.chapter(family, index, highlight: nil)) }
        case .verse(let chapter, let verse): if let family { state.go(.chapter(family, chapter, highlight: verse...verse)) }
        case nil: break
        }
    }

    private var list: some View {
        // The open chapter stays in sight in the list, so the ones around it are a click away.
        ScrollViewReader { proxy in
            chapterList
                .onAppear { if let currentChapter { proxy.scrollTo(Row.chapter(currentChapter), anchor: .center) } }
                .onChange(of: currentChapter) { _, index in
                    if let index { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Row.chapter(index)) } }
                }
        }
    }

    private var chapterList: some View {
        List(selection: Binding(get: { selected }, set: { open($0) })) {
            if searching {
                if let book {
                    if let place = ReaderGoTo.find(state.query, in: book) {
                        Section {
                            ReaderSidebarRow(symbol: "arrow.turn.down.right", title: Self.placeName(book.chapters[place.chapter], verse: place.verse),
                                             trailing: L("git ↩", "go ↩"))
                                .tag(Row.goTo(place.chapter, place.verse))
                        } header: { header(L("Ayete git", "Go to the verse")) }
                    }
                    if !matches.isEmpty {
                        Section {
                            ForEach(matches, id: \.self) { chapterRow(book, $0) }
                        } header: { header(book.chapters.first?.ref == nil ? L("Sureler", "Suras") : L("Bölümler", "Chapters")) }
                    }
                    Section {
                        if verseHits.isEmpty {
                            Text(matches.isEmpty ? L("Sonuç yok", "No results") : L("Ayetlerde yok", "Not in the verses"))
                                .font(Theme.small).foregroundStyle(Theme.textMuted)
                                .selectionDisabled()
                        }
                        ForEach(verseHits, id: \.self) { hit in verseRow(book, hit) }
                    } header: {
                        header(verseHits.count >= 60 ? L("Ayetler · ilk 60", "Verses · first 60") : L("Ayetler · \(verseHits.count)", "Verses · \(verseHits.count)"))
                    }
                    let found = markHits
                    if !found.isEmpty {
                        Section {
                            ForEach(found) { mark in
                                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                                    Image(systemName: "highlighter").font(Theme.small).foregroundStyle(Theme.textMuted)
                                        .frame(width: Theme.settingsIcon)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(verbatim: mark.label(in: book)).font(Theme.body).lineLimit(1)
                                        Text(verbatim: mark.hasNote ? mark.note : mark.quote).font(Theme.small).foregroundStyle(Theme.textMuted)
                                            .lineLimit(2) // nabiz-ui: ignore a search result's snippet in the window sidebar, not a panel row
                                    }
                                }
                                .tag(Row.mark(mark.id))
                            }
                        } header: { header(L("Notlarım · \(found.count)", "My notes · \(found.count)")) }
                    }
                }
            } else {
                if !reading.plans.isEmpty || DailyQuote.today(sources) != nil || place != nil || !familyMarks.isEmpty || !familyBookmarks.isEmpty {
                    Section {
                        // One row per book you're reading, its day on the right.
                        ForEach(reading.plans.compactMap(\.book)) { book in
                            ReaderSidebarRow(symbol: "book.pages", title: book.title,
                                             trailing: reading.readToday(book) ? L("okundu", "read") : reading.progress(book))
                                .tag(Row.today(book))
                        }
                        if DailyQuote.today(sources) != nil {
                            ReaderSidebarRow(symbol: "quote.opening", title: L("Günün sözü", "Quote of the day"), trailing: nil)
                                .tag(Row.quote)
                        }
                        if let book, let place {
                            ReaderSidebarRow(symbol: "bookmark", title: L("Kaldığın yer", "Where you left off"),
                                             trailing: Self.placeName(book.chapters[place.chapter], verse: place.verse))
                                .tag(Row.place)
                        }
                        if !familyMarks.isEmpty || !familyBookmarks.isEmpty {
                            ReaderSidebarRow(symbol: "highlighter", title: L("Notlarım", "My notes"),
                                             trailing: "\(familyMarks.count + familyBookmarks.count)")
                                .tag(Row.notes)
                        }
                    } header: { header(L("Bugün", "Today")) }
                }
                if let book, !familyBookmarks.isEmpty {
                    Section(isExpanded: expanded("bookmarks")) {
                        ForEach(ReadingMarkStore.ordered(familyBookmarks, in: book)) { bookmark in
                            ReaderSidebarRow(symbol: "bookmark.fill", title: bookmark.label(in: book), trailing: nil)
                                .help(snippet(bookmark, book))
                                .tag(Row.bookmark(bookmark.id))
                                .contextMenu {
                                    Button(L("Yer imini kaldır", "Remove the bookmark"), systemImage: "bookmark.slash") {
                                        ReadingMarkStore.shared.deleteBookmark(bookmark.id)
                                    }
                                }
                        }
                    } header: { header(L("Yer imleri · \(familyBookmarks.count)", "Bookmarks · \(familyBookmarks.count)")) }
                }
                if let book, let id = family {
                    if book.chapters.first?.ref == nil {
                        Section(isExpanded: expanded(id.rawValue)) {
                            ForEach(book.chapters.indices, id: \.self) { chapterRow(book, $0) }
                        } header: { header(L("Sureler", "Suras")) }
                    } else {
                        ForEach(Self.groups(book), id: \.code) { group in
                            Section(isExpanded: expanded("\(id.rawValue):\(group.code)", open: group.indexes.contains(currentChapter ?? -1))) {
                                ForEach(group.indexes, id: \.self) { chapterRow(book, $0) }
                            } header: { header(group.name) }
                        }
                    }
                } else {
                    Section {
                        Text(L("Bölümleri görmek için bir kitap indir.", "Download a book to see its chapters."))
                            .font(Theme.small).foregroundStyle(Theme.textMuted)
                            .selectionDisabled()
                    } header: { header(L("Kitap", "Book")) }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollIndicators(.automatic)
        .scrollContentBackground(.hidden)
        .task(id: "\(state.query)|\(family?.rawValue ?? "")|\(book != nil)") {
            let query = state.query
            guard let book, query.trimmingCharacters(in: .whitespaces).count >= 3 else { verseHits = []; return }
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let found = await Task.detached(priority: .userInitiated) { book.search(query) }.value
            if !Task.isCancelled { verseHits = found }
        }
    }

    /// A verse found by search: where it is, and the start of its text.
    private func verseRow(_ book: Book, _ hit: VerseHit) -> some View {
        let place = Self.placeName(book.chapters[hit.chapter], verse: hit.verse)
        return HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: "text.quote").font(Theme.small).foregroundStyle(Theme.textMuted)
                .frame(width: Theme.settingsIcon)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: place).font(Theme.body).lineLimit(1)
                Text(verbatim: hit.text).font(Theme.small).foregroundStyle(Theme.textMuted)
                    .lineLimit(2) // nabiz-ui: ignore a search result's snippet in the window sidebar, not a panel row
            }
        }
        .tag(Row.verse(hit.chapter, hit.verse))
    }

    private var currentChapter: Int? {
        if case .chapter(let index) = selected { return index }
        return nil
    }

    /// Your marks in the open book.
    private var familyMarks: [ReadingMark] { family.map { ReadingMarkStore.shared.marks($0) } ?? [] }
    private var familyBookmarks: [ReadingBookmark] { family.map { ReadingMarkStore.shared.bookmarks($0) } ?? [] }

    /// The start of a bookmarked verse, for its row's tooltip.
    private func snippet(_ bookmark: ReadingBookmark, _ book: Book) -> String {
        guard let place = bookmark.placed(in: book),
              let verse = book.chapters[place.chapter].verses.first(where: { $0.n == place.verse }) else { return "" }
        return String(ReaderComposer.words(verse).prefix(160))
    }

    /// Marks whose words or note hold every word typed.
    private var markHits: [ReadingMark] {
        let words = Fuzzy.fold(state.query).split(separator: " ").map(String.init).filter { $0.count >= 2 }
        guard !words.isEmpty, let book else { return [] }
        let hits = familyMarks.filter { mark in
            let text = Fuzzy.fold(mark.quote + " " + mark.note)
            return words.allSatisfy { text.contains($0) }
        }
        return ReadingMarkStore.ordered(hits, in: book)
    }

    /// Where you left off in the open book, once you're past its first verse.
    private var place: (chapter: Int, verse: Int)? {
        _ = state.placeRevision
        guard let book, let family, let place = ReaderPlace.place(family, in: book),
              place.chapter > 0 || place.verse != book.chapters.first?.verses.first?.n else { return nil }
        return place
    }

    /// "Bakara 255", "Matta 5:9".
    static func placeName(_ chapter: Book.Chapter, verse: Int) -> String {
        chapter.ref == nil ? "\(chapter.name) \(verse)" : "\(chapter.name):\(verse)"
    }

    /// A chapter on the same grid: its number where a page's icon sits, its name after it, the verse count at the end.
    private func chapterRow(_ book: Book, _ index: Int) -> some View {
        let chapter = book.chapters[index]
        return HStack(spacing: Theme.Spacing.s) {
            // A sura's number in the icon column; a Bible chapter's number is its name, so the column stays empty.
            Text(verbatim: chapter.ref == nil ? "\(chapter.number)" : "").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                .frame(width: Theme.settingsIcon, height: Theme.settingsIcon)
            Text(verbatim: chapter.ref == nil ? chapter.name : L("\(chapter.number). bölüm", "Chapter \(chapter.number)"))
                .font(Theme.body).lineLimit(1)
            Spacer(minLength: 0)
            Text(verbatim: "\(chapter.verses.count)").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                .help(L("\(chapter.verses.count) ayet", "\(chapter.verses.count) verses"))
        }
        .tag(Row.chapter(index))
        .id(Row.chapter(index))
    }

    private func header(_ title: String) -> some View {
        Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
    }

    /// Each section remembers if it is folded; a Bible book starts open while you read in it.
    private func expanded(_ key: String, open: Bool = true) -> Binding<Bool> {
        let flipped = Set(collapsed.split(separator: "|").map(String.init))
        return Binding(get: { flipped.contains(key) ? !open : open }, set: { value in
            var set = flipped
            if value == open { set.remove(key) } else { set.insert(key) }
            collapsed = set.sorted().joined(separator: "|")
        })
    }

    /// The Bible's chapters under their books ("MAT.5" → Matta).
    static func groups(_ book: Book) -> [(name: String, code: String, indexes: [Int])] {
        var result: [(name: String, code: String, indexes: [Int])] = []
        for (offset, chapter) in book.chapters.enumerated() {
            let code = chapter.ref?.split(separator: ".").first.map(String.init) ?? ""
            if result.last?.code == code {
                result[result.count - 1].indexes.append(offset)
            } else {
                let name = chapter.name.split(separator: " ").dropLast().joined(separator: " ")
                result.append((name.isEmpty ? chapter.name : name, code, [offset]))
            }
        }
        return result
    }

    /// Which book: every downloaded one, and the books sheet for more; the chat's footer line.
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Spacing.xs) {
                Menu {
                    ForEach(BookID.Family.allCases.filter { books.isInstalled($0.reading) }) { book in
                        Button(book.title) {
                            // The book opens where you left it, which needs it loaded to find that chapter.
                            Task {
                                let loaded = await books.load(book)
                                state.go(.chapter(book, loaded.flatMap { ReaderPlace.place(book, in: $0)?.chapter } ?? 0, highlight: nil))
                            }
                        }
                    }
                    Divider()
                    Button(L("Kitapları yönet…", "Manage books…"), systemImage: "books.vertical") {
                        KomutaSheets.shared.books = true
                    }
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "books.vertical")
                        Text(verbatim: family?.title ?? L("Kitaplar", "Books")).lineLimit(1)
                    }
                    .font(Theme.body)
                    .foregroundStyle(Theme.textMuted)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(Theme.textMuted)
                .fixedSize()
                .help(L("Kitap seç", "Pick a book"))
                Spacer()
            }
            .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
            .frame(height: Theme.sidebarFooter)
        }
    }
}

/// A row like Settings' page rows: a white symbol on an accent tile, the name, and a note at the end.
private struct ReaderSidebarRow: View {
    let symbol: String
    let title: String
    let trailing: String?

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: symbol)
                .font(Theme.small)
                .foregroundStyle(.white)
                .frame(width: Theme.settingsIcon, height: Theme.settingsIcon)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            Text(verbatim: title).font(Theme.body).lineLimit(1)
            Spacer(minLength: 0)
            if let trailing { Text(verbatim: trailing).font(Theme.small).foregroundStyle(Theme.textMuted) }
        }
    }
}

// MARK: - The page

/// The right side, in the chat transcript's column (740 pt, the same insets) and reading size.
private struct ReaderPage: View {
    let state: ReaderState
    let family: BookID.Family?
    @AppStorage(Prefs.readingOriginal) private var showOriginal = false
    @AppStorage(Prefs.readingTextSize) private var textSize = 2
    private let books = BookStore.shared
    private let reading = ReadingStore.shared
    /// Books whose next reading you chose to start right after finishing today's.
    @State private var readingAhead: Set<BookID.Family> = []

    /// Where a grouped Settings form puts its text: the group's 20 pt inset plus `Theme.formInset` inside it.
    static let inset: CGFloat = 20 + Theme.formInset
    /// A settings page's first line sits this far under the bar.
    static let top: CGFloat = 20

    /// The chat's reading size, 2 pt smaller or larger per step.
    private var size: CGFloat { Theme.chatText + CGFloat(min(max(textSize, 0), 5) - 2) * 2 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch state.content {
                    case .quote(let quote): quotePage(quote)
                    case .chapter(let id, let index, let highlight): chapterPage(id, index, highlight: highlight)
                    case .today(let family): todayPage(family)
                    case .notes(let family): notesPage(family)
                    }
                }
                // Left-aligned on Settings' grid: the text starts where a settings page's text does, 30 pt in.
                .frame(maxWidth: 740, alignment: .leading)
                .padding(.leading, ReaderPage.inset)
                .padding(.trailing, ReaderPage.inset)
                .padding(.vertical, ReaderPage.top)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(pageKey)
            }
            .scrollIndicators(.automatic)
            .onChange(of: pageKey) {
                // A page opening at a verse scrolls there itself; SwiftUI going to the top as well would undo it.
                if !opensAtVerse { proxy.scrollTo(pageKey, anchor: .top) }
            }
        }
        .overlay(alignment: .bottom) {
            if let selection = state.selection, family != nil, book != nil {
                let touched = touchedMarks(selection)
                ReaderSelectionBar(label: book.map { ReadingMark.label(from: (selection.start.chapter, selection.start.verse),
                                                                       to: (selection.end.chapter, selection.end.verse), in: $0) } ?? "",
                                   colour: touched.first { $0.style == .highlight }.map { $0.color ?? .yellow },
                                   underlined: touched.contains { $0.style == .underline },
                                   bookmarked: bookmarkVerses.contains(ReaderVerse(chapter: selection.start.chapter, verse: selection.start.verse)),
                                   noted: touched.contains(where: \.hasNote)) { perform($0) }
                    .padding(.bottom, Theme.Spacing.l)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: state.selection)
        .onChange(of: state.listenRequest) { listen(from: state.top) }
    }

    /// The page's verses as sections, for reading aloud.
    private var pageSections: [ReaderSection] {
        guard let book else { return [] }
        switch state.content {
        case .chapter(_, let index, _):
            return book.chapters.indices.contains(index) ? [ReaderSection(chapter: index, verses: book.chapters[index].verses)] : []
        case .today(let family):
            guard let portion = reading.portion(family) else { return [] }
            return ReaderPage.byChapter(portion.verses(in: book)).map { ReaderSection(chapter: $0.chapter, verses: $0.verses) }
        case .quote(let quote):
            guard let ref = quote.ref, let index = book.chapterIndex(ref) else { return [] }
            let from = max(1, ref.verses.lowerBound - 3), to = ref.verses.upperBound + 3
            return [ReaderSection(chapter: index, verses: book.chapters[index].verses.filter { (from...to).contains($0.n) })]
        case .notes: return []
        }
    }

    /// Reads the page aloud from a verse (or its top).
    private func listen(from start: ReaderVerse?) {
        guard let family else { return }
        ReaderSpeech.shared.start(ReaderSpeech.lines(pageSections, from: start, original: original, family: family))
    }

    /// Whether the page opens at a verse: a quote's in its chapter, or where you left off.
    private var opensAtVerse: Bool {
        guard let book else { return false }
        switch state.content {
        case .quote, .notes: return false
        case .chapter(let id, let index, let highlight): return highlight != nil || resume(id, chapter: index, in: book) != nil
        case .today(let family): return todayResume(family, in: book) != nil
        }
    }

    private var book: Book? { family.flatMap { books.cached($0) } }

    private var original: Book? {
        guard showOriginal, let source = family?.original, books.isInstalled(source) else { return nil }
        return books.cached(source)
    }

    private var pageKey: String {
        switch state.content {
        case .quote(let quote): "q:\(quote.id)"
        case .chapter(let id, let index, _): "c:\(id.rawValue):\(index)"
        case .today(let family): "t:\(family.rawValue):\(reading.plan(family)?.done ?? -1)"
        case .notes(let family): "n:\(family.rawValue)"
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func quotePage(_ quote: Quote) -> some View {
        Text(verbatim: "\(quote.source.title) · \(quote.who)").font(Theme.body).foregroundStyle(Theme.textMuted)
        Text(verbatim: quote.text)
            .font(Theme.scaled(size * 1.4, weight: .semibold)).foregroundStyle(Theme.text)
            .lineSpacing(size * 0.2).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Theme.Spacing.s)
        HStack(spacing: Theme.Spacing.s) {
            ChipButton(chip: StarterChip(title: L("Kopyala", "Copy"), symbol: "doc.on.doc") { Monitor.panelActions.copy(quote.copyText) })
            if let ref = quote.ref, let book, let index = book.chapterIndex(ref) {
                ChipButton(chip: StarterChip(title: L("Bölümün tamamı", "Whole chapter"), symbol: "book") {
                    state.go(.chapter(ref.family, index, highlight: ref.verses))
                })
            }
            if let link = quote.link {
                ChipButton(chip: StarterChip(title: L("Tarayıcıda aç", "Open in browser"), symbol: "safari") { NSWorkspace.shared.open(link) })
            }
        }
        .padding(.top, Theme.Spacing.l)
        if let ref = quote.ref {
            context(ref).padding(.top, Theme.Spacing.xl + 4)
        }
    }

    @ViewBuilder
    private func context(_ ref: BookRef) -> some View {
        let id = ref.family
        if let book, let index = book.chapterIndex(ref) {
            let chapter = book.chapters[index]
            let from = max(1, ref.verses.lowerBound - 3), to = ref.verses.upperBound + 3
            ReaderTextView(sections: [ReaderSection(chapter: index, title: chapter.name, detail: L("bağlamıyla", "in context"),
                                                    verses: chapter.verses.filter { (from...to).contains($0.n) })],
                           highlight: ReaderHighlight(chapter: index, verses: ref.verses), original: original, size: size,
                           marks: placedMarks, onSelect: { state.selection = $0 }, onAction: { perform($0) }, onNote: { editNote($0) },
                           bookmarks: bookmarkVerses, speaking: ReaderSpeech.shared.current, selected: state.selection != nil)
        } else if books.isInstalled(id.reading) {
            ProgressView().controlSize(.small)
        } else {
            DownloadPrompt(id: id.reading, why: L("Bu ayeti öncesi ve sonrasıyla burada okumak için kitabı indir.",
                                          "Download the book to read this verse here with the verses around it."))
        }
    }

    @ViewBuilder
    private func chapterPage(_ id: BookID.Family, _ index: Int, highlight: ClosedRange<Int>?) -> some View {
        if let book, book.chapters.indices.contains(index) {
            let chapter = book.chapters[index]
            heading(chapter.name, detail: chapterDetail(book, chapter))
            ReaderTextView(sections: [ReaderSection(chapter: index, verses: chapter.verses)],
                           highlight: highlight.map { ReaderHighlight(chapter: index, verses: $0) }, original: original, size: size,
                           jump: highlight.map { ReaderScrollTarget(chapter: index, verse: $0.lowerBound, anchor: 0.2) },
                           resume: resume(id, chapter: index, in: book),
                           onTopVerse: {
                               state.remember(id, chapter: $0.chapter, verse: $0.verse, in: book)
                               state.top = ReaderVerse(chapter: $0.chapter, verse: $0.verse)
                           },
                           marks: placedMarks, onSelect: { state.selection = $0 }, onAction: { perform($0) }, onNote: { editNote($0) },
                           bookmarks: bookmarkVerses, speaking: ReaderSpeech.shared.current, selected: state.selection != nil)
                .onAppear {
                    // Opening a chapter makes it the place to come back to, unless you were further on in it already.
                    if ReaderPlace.place(id, in: book)?.chapter != index {
                        state.remember(id, chapter: index, verse: chapter.verses.first?.n ?? 1, in: book)
                    }
                }
            HStack {
                if index > 0 {
                    ChipButton(chip: StarterChip(title: book.chapters[index - 1].name, symbol: "chevron.left") {
                        state.go(.chapter(id, index - 1, highlight: nil))
                    })
                }
                Spacer()
                if index < book.chapters.count - 1 {
                    ChipButton(chip: StarterChip(title: book.chapters[index + 1].name, symbol: "chevron.right") {
                        state.go(.chapter(id, index + 1, highlight: nil))
                    })
                }
            }
            .padding(.top, Theme.Spacing.xl + 4)
        } else if books.isInstalled(id.reading) {
            ProgressView().controlSize(.small)
        } else {
            DownloadPrompt(id: id.reading, why: L("Bu bölümü okumak için kitabı indir.", "Download the book to read this chapter."))
        }
    }

    @ViewBuilder
    private func todayPage(_ current: BookID.Family) -> some View {
        if let plan = reading.plan(current) {
            let id = current.reading
            if plan.finished {
                Prompt(symbol: "checkmark.seal", title: L("\(current.title) bitti", "\(current.title), finished"),
                       detail: L("\(plan.days) günlük planı tamamladın. İstersen yeniden başla.",
                                 "You've completed the \(plan.days)-day plan. Start again if you like."))
                startChips(current)
            } else if reading.readToday(current) && !readingAhead.contains(current) {
                Prompt(symbol: "checkmark.circle", title: L("Bugünkü okuma tamam", "Today's reading is done"),
                       detail: reading.label(current).isEmpty ? reading.progress(current)
                           : L("Yarın: \(reading.label(current))", "Tomorrow: \(reading.label(current))"))
                HStack(spacing: Theme.Spacing.s) {
                    ChipButton(chip: StarterChip(title: L("Yarınkini şimdi oku", "Read tomorrow's now"), symbol: "arrow.right") {
                        readingAhead.insert(current)
                    })
                    let others = reading.active.compactMap(\.book).filter { $0 != current && !reading.readToday($0) }
                    ForEach(others) { other in
                        ChipButton(chip: StarterChip(title: other.title, symbol: "book.pages") { state.go(.today(other)) })
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, Theme.Spacing.l)
            } else if !books.isInstalled(id) {
                DownloadPrompt(id: id, why: L("Okuma planın için kitabı indir.", "Download the book for your reading plan."))
            } else if let book, let portion = reading.portion(current) {
                let items = portion.verses(in: book)
                let minutes = ReaderPage.minutes(items.map(\.verse))
                Text(verbatim: "\(reading.progress(current)) · " + L("yaklaşık \(minutes) dakika", "about \(minutes) min"))
                    .font(Theme.body).foregroundStyle(Theme.textMuted)
                Text(verbatim: reading.label(current))
                    .font(Theme.scaled(Theme.chatText * 1.73, weight: .semibold)).foregroundStyle(Theme.text)
                    .padding(.top, Theme.Spacing.xs)
                if reading.readToday(current) {
                    Text(L("Bugünkünü okudun; bu, yarınki. İstersen şimdi oku.", "You've read today's; this is tomorrow's, if you'd like to go on."))
                        .font(Theme.body).foregroundStyle(Theme.textMuted).padding(.top, Theme.Spacing.m)
                }
                let day = plan.done
                ReaderTextView(sections: ReaderPage.byChapter(items).map { group in
                                   let chapter = book.chapters[group.chapter]
                                   return ReaderSection(chapter: group.chapter, title: chapter.name,
                                                        detail: group.verses.first?.n == 1 ? chapterDetail(book, chapter) : nil,
                                                        verses: group.verses)
                               },
                               original: original, size: size, resume: todayResume(current, in: book),
                               onTopVerse: {
                                   ReaderPlace.rememberToday(current, day: day, chapter: $0.chapter, verse: $0.verse, in: book)
                                   state.top = ReaderVerse(chapter: $0.chapter, verse: $0.verse)
                               },
                               marks: placedMarks, onSelect: { state.selection = $0 }, onAction: { perform($0) }, onNote: { editNote($0) },
                           bookmarks: bookmarkVerses, speaking: ReaderSpeech.shared.current, selected: state.selection != nil)
                    .padding(.top, Theme.Spacing.xl + 4)
                ChipButton(chip: StarterChip(title: reading.readToday(current) ? L("Bunu da okudum", "Done with this one too")
                                                                              : L("Bugünkünü okudum", "I've read today's"),
                                             symbol: "checkmark") {
                    readingAhead.remove(current)
                    reading.markRead(current)
                })
                    .padding(.top, Theme.Spacing.xl + 4)
                // Talking it over: a summary, questions to think about, or your own; one under another when narrow.
                let talk = ForEach(ReaderAITask.forReading, id: \.self) { task in
                    ChipButton(chip: StarterChip(title: task.title, symbol: task.symbol) {
                        let verses = items.map { (chapter: $0.chapter, verse: $0.verse.n) }
                        ReaderChat.shared.ask(task, passage: ReaderAI.passage(current, book: book, original: original, verses: verses,
                                                                              notes: marks(on: verses)), family: current)
                    })
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Spacing.s) { talk }
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) { talk }
                }
                .padding(.top, Theme.Spacing.m)
            } else {
                ProgressView().controlSize(.small)
            }
        } else {
            Prompt(symbol: "book.pages", title: L("\(current.title) için okuma planı", "A reading plan for \(current.title)"),
                   detail: L("Kitap seçtiğin gün sayısına bölünür; her gün bir parça okursun.",
                             "The book is split into the days you pick; you read one part a day."))
            if books.isInstalled(current.reading) {
                startChips(current)
            } else {
                BookDownloadButton(id: current.reading).frame(maxWidth: .infinity).padding(.top, Theme.Spacing.l)
            }
        }
    }

    /// "30 days · 90 days · 365 days…": starts a plan for this book.
    private func startChips(_ family: BookID.Family) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            ForEach(ReadingStore.lengths, id: \.self) { days in
                ChipButton(chip: StarterChip(title: L("\(days) gün", "\(days) days"), symbol: "calendar") {
                    readingAhead.remove(family)
                    reading.start(family, days: days)
                })
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
    }

    // MARK: Pieces

    private func heading(_ title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(verbatim: title).font(Theme.scaled(Theme.chatText * 1.73, weight: .semibold)).foregroundStyle(Theme.text)
            if let detail { Text(verbatim: detail).font(Theme.body).foregroundStyle(Theme.textMuted) }
        }
        .padding(.bottom, Theme.Spacing.l)
    }

    private func chapterDetail(_ book: Book, _ chapter: Book.Chapter) -> String {
        book.chapters.first?.ref == nil
            ? L("\(chapter.n). sure · \(chapter.verses.count) ayet", "Sura \(chapter.n) · \(chapter.verses.count) verses")
            : L("\(chapter.verses.count) ayet", "\(chapter.verses.count) verses")
    }

    // MARK: Marks and notes

    /// Bookmarked verses of this book, placed in it.
    private var bookmarkVerses: Set<ReaderVerse> {
        guard let family, let book else { return [] }
        return Set(ReadingMarkStore.shared.bookmarks(family).compactMap { $0.placed(in: book) })
    }

    /// Your marks in this book, placed in it.
    private var placedMarks: [PlacedMark] {
        guard let family, let book else { return [] }
        return ReadingMarkStore.shared.marks(family).compactMap { $0.placed(in: book, reading: family.reading) }
    }

    /// Your marks over any of these verses.
    private func marks(on verses: [(chapter: Int, verse: Int)]) -> [ReadingMark] {
        guard let family, let book else { return [] }
        return ReadingMarkStore.shared.marks(family).filter { mark in
            guard let placed = mark.placed(in: book, reading: family.reading) else { return false }
            return verses.contains { placed.contains(chapter: $0.chapter, verse: $0.verse) }
        }
    }

    private func touchedMarks(_ selection: ReaderSelection) -> [ReadingMark] { marks(on: selection.verses) }

    /// What the bar, the right-click menu and the shortcuts do with the selection.
    private func perform(_ action: ReaderAction) {
        guard let selection = state.selection, let family, let book else { return }
        let store = ReadingMarkStore.shared
        switch action {
        case .highlight(let colour):
            MarkerColor.last = colour
            if let mark = selection.mark(family, in: book, style: .highlight, color: colour == .yellow ? nil : colour) { store.add(mark) }
            state.selection = nil
        case .underline:
            if let mark = selection.mark(family, in: book, style: .underline) { store.add(mark) }
            state.selection = nil
        case .bookmark:
            guard book.chapters.indices.contains(selection.start.chapter) else { return }
            let added = store.toggleBookmark(family, chapter: book.chapters[selection.start.chapter].key, verse: selection.start.verse)
            let label = ReadingMark.label(from: (selection.start.chapter, selection.start.verse), to: (selection.start.chapter, selection.start.verse), in: book)
            Monitor.panelActions.flash(added ? L("Yer imi: \(label)", "Bookmarked: \(label)") : L("Yer imi kaldırıldı", "Bookmark removed"))
            state.selection = nil
        case .listen:
            listen(from: ReaderVerse(chapter: selection.start.chapter, verse: selection.start.verse))
            state.selection = nil
        case .clear:
            store.clearStyle(Set(touchedMarks(selection).filter { $0.style != nil }.map(\.id)))
            state.selection = nil
        case .unmark(let underline):
            let style: ReadingMark.Style = underline ? .underline : .highlight
            store.clearStyle(Set(touchedMarks(selection).filter { $0.style == style }.map(\.id)))
            state.selection = nil
        case .deselect:
            state.selection = nil
        case .note:
            let label = ReadingMark.label(from: (selection.start.chapter, selection.start.verse), to: (selection.end.chapter, selection.end.verse), in: book)
            if let existing = touchedMarks(selection).first(where: \.hasNote) {
                editNote(existing.id)
            } else {
                state.editing = ReaderNoteEdit(markID: nil, newMark: selection.mark(family, in: book, style: nil), label: label,
                                               quote: selection.quote, text: "")
            }
        case .copy:
            let label = ReadingMark.label(from: (selection.start.chapter, selection.start.verse), to: (selection.end.chapter, selection.end.verse), in: book)
            Monitor.panelActions.copy("«\(selection.quote)»\n— \(family.title), \(label)")
        case .ask(let task):
            let passage = ReaderAI.passage(family, book: book, original: original, verses: selection.verses, quote: selection.quote,
                                           notes: touchedMarks(selection))
            ReaderChat.shared.ask(task, passage: passage, family: family)
        }
    }

    private func editNote(_ id: UUID) {
        guard let mark = ReadingMarkStore.shared.mark(id), let book else { return }
        state.editing = ReaderNoteEdit(markID: id, newMark: nil, label: mark.label(in: book), quote: mark.quote, text: mark.note)
    }

    @ViewBuilder
    private func notesPage(_ family: BookID.Family) -> some View {
        let marks = ReadingMarkStore.shared.marks(family)
        let bookmarks = ReadingMarkStore.shared.bookmarks(family)
        heading(L("Notlarım", "My notes"), detail: "\(family.title) · " + L("\(marks.count) işaret · \(bookmarks.count) yer imi",
                                                                            "\(marks.count) marks · \(bookmarks.count) bookmarks"))
        if let book {
            if !bookmarks.isEmpty {
                Text(L("Yer imleri", "Bookmarks")).font(Theme.bodyStrong).foregroundStyle(Theme.textMuted)
                    .padding(.bottom, Theme.Spacing.s)
                ForEach(ReadingMarkStore.ordered(bookmarks, in: book)) { bookmark in
                    ReaderBookmarkRow(label: bookmark.label(in: book), text: bookmark.placed(in: book).flatMap { place in
                        book.chapters[place.chapter].verses.first { $0.n == place.verse }.map(ReaderComposer.words)
                    } ?? "") {
                        if let place = bookmark.placed(in: book) { state.go(.chapter(family, place.chapter, highlight: place.verse...place.verse)) }
                    } remove: { ReadingMarkStore.shared.deleteBookmark(bookmark.id) }
                }
                .padding(.bottom, Theme.Spacing.xs)
                Spacer().frame(height: Theme.Spacing.l)
            }
            if marks.isEmpty && bookmarks.isEmpty {
                Prompt(symbol: "highlighter", title: L("Henüz bir şey işaretlemedin", "Nothing marked yet"),
                       detail: L("Okurken bir ayetin numarasına tıkla ya da kelimeleri seç: renkle işaretle, altını çiz, not ekle ya da yer imi koy (⌘D). Hepsi burada toplanır.",
                                 "While reading, click a verse's number or select some words: highlight them, underline them, add a note or bookmark the verse (⌘D). They all gather here."))
            } else if !marks.isEmpty || !bookmarks.isEmpty {
                let actions = Group {
                    ChipButton(chip: StarterChip(title: L("Notlarımla AI'ya sor", "Ask AI with my notes"), symbol: "sparkles") {
                        ReaderChat.shared.compose((L("\(family.title) notlarım", "My notes on \(family.title)"),
                                                   ReadingMarkStore.markdown(marks, family: family, book: book, bookmarks: bookmarks)), family: family)
                    })
                    ChipButton(chip: StarterChip(title: L("Nabız Notlarına aktar", "Send to Nabız Notes"), symbol: "note.text") {
                        NoteWindow.show(NoteStore.shared.create(ReadingMarkStore.markdown(marks, family: family, book: book, bookmarks: bookmarks)))
                    })
                    ChipButton(chip: StarterChip(title: L("Markdown olarak kopyala", "Copy as Markdown"), symbol: "doc.on.doc") {
                        Monitor.panelActions.copy(ReadingMarkStore.markdown(marks, family: family, book: book, bookmarks: bookmarks))
                    })
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Spacing.s) { actions }
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) { actions }
                }
                .padding(.bottom, Theme.Spacing.l)
                ForEach(ReadingMarkStore.ordered(marks, in: book)) { mark in
                    ReaderMarkRow(mark: mark, label: mark.label(in: book)) {
                        if let placed = mark.placed(in: book, reading: family.reading) {
                            let last = placed.start.chapter == placed.end.chapter ? placed.end.verse : placed.start.verse
                            state.go(.chapter(family, placed.start.chapter, highlight: placed.start.verse...max(placed.start.verse, last)))
                        }
                    } edit: { editNote(mark.id) }
                }
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }

    /// Where you left off in this chapter, if past its first verse.
    private func resume(_ id: BookID.Family, chapter index: Int, in book: Book) -> ReaderScrollTarget? {
        guard let place = ReaderPlace.place(id, in: book), place.chapter == index,
              place.verse != book.chapters[index].verses.first?.n else { return nil }
        return ReaderScrollTarget(chapter: index, verse: place.verse, anchor: 0)
    }

    /// Where you left off in today's reading, if past its first verse.
    private func todayResume(_ family: BookID.Family, in book: Book) -> ReaderScrollTarget? {
        guard let plan = reading.plan(family), let portion = reading.portion(family),
              let place = ReaderPlace.today(family, day: plan.done, in: book),
              let first = portion.verses(in: book).first, (place.chapter, place.verse) != (first.chapter, first.verse.n) else { return nil }
        return ReaderScrollTarget(chapter: place.chapter, verse: place.verse, anchor: 0)
    }

    static func byChapter(_ items: [(chapter: Int, verse: Book.Verse)]) -> [(chapter: Int, verses: [Book.Verse])] {
        var result: [(chapter: Int, verses: [Book.Verse])] = []
        for item in items {
            if result.last?.chapter == item.chapter { result[result.count - 1].verses.append(item.verse) } else { result.append((item.chapter, [item.verse])) }
        }
        return result
    }

    /// Reading time at about 180 words a minute.
    static func minutes(_ verses: [Book.Verse]) -> Int {
        let words = verses.reduce(0) { $0 + $1.t.split(whereSeparator: \.isWhitespace).count }
        return max(1, Int((Double(words) / 180).rounded()))
    }
}

/// An empty page: a symbol, a line, a hint, as the chat's welcome.
private struct Prompt: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            Image(systemName: symbol).font(Theme.scaled(40)).foregroundStyle(Theme.textMuted)
            Text(verbatim: title).font(Theme.scaled(Theme.chatText * 1.73, weight: .semibold)).foregroundStyle(Theme.text)
            Text(verbatim: detail).font(Theme.body).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.xxl * 3)
    }
}

private struct DownloadPrompt: View {
    let id: BookID
    let why: String

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            Prompt(symbol: "arrow.down.circle", title: id.title, detail: why)
            BookDownloadButton(id: id)
            Text(verbatim: id.credit).font(Theme.small).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Download The Quran in Turkish (0.3 MB)", its progress and any problem: the same control in Settings and the window.
struct BookDownloadButton: View {
    let id: BookID
    /// Just "Download", where the book's name and size are already beside it.
    var compact = false
    private let store = BookStore.shared

    var body: some View {
        switch store.state(id) {
        case .installed:
            Text(L("İndirildi", "Downloaded")).font(Theme.small).foregroundStyle(Theme.textMuted)
        case .downloading:
            HStack(spacing: Theme.Spacing.s) {
                ProgressView().controlSize(.small)
                Text(L("İndiriliyor…", "Downloading…")).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
        case .none:
            Button(compact ? L("İndir", "Download")
                           : L("\(id.title) indir (\(Format.bytes(UInt64(id.size))))", "Download \(id.title) (\(Format.bytes(UInt64(id.size))))")) {
                store.download(id)
            }
        case .failed(let problem):
            HStack(spacing: Theme.Spacing.s) {
                Text(verbatim: problem).font(Theme.small).foregroundStyle(Theme.warning.mark)
                Button(L("Tekrar dene", "Try again")) { store.download(id) }
            }
        }
    }
}
