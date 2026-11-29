// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// The reading window, built like the AI chat: a sidebar (search, today's reading, the quote of the day, then the
/// book's chapters) and the page on the right in the chat's column, type and spacing. A verse of the day opens with
/// the verses around it; a chapter at its highlighted verses; today's reading ends with Done.
@MainActor
enum ReaderWindow {
    enum Content: Equatable {
        case quote(Quote)
        case chapter(BookID.Family, Int, highlight: ClosedRange<Int>?)
        case today(BookID.Family)
    }

    private static var window: NSWindow?
    static let state = ReaderState()

    static func show(_ content: Content) {
        state.go(content)
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: ReaderView(state: state)))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            // The same window shell as the chat and Settings: one bar, the window buttons centred in it.
            WindowChrome.apply(window)
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 720, height: 480)
            window.setContentSize(NSSize(width: 980, height: 720))
            window.setFrameAutosaveName("NabizReader")
            if window.frame.origin == .zero { window.center() }
            self.window = window
        }
        window?.title = L("Nabız · Okuma", "Nabız · Reading")
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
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

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func go(_ next: ReaderWindow.Content) {
        guard next != content else { return }
        back.append(content)
        forward = []
        content = next
    }

    func goBack() {
        guard let previous = back.popLast() else { return }
        forward.append(content)
        content = previous
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(content)
        content = next
    }
}

struct ReaderView: View {
    let state: ReaderState
    @AppStorage("readerSidebarVisible") private var sidebarVisible = true
    @AppStorage("readerSidebarWidth") private var sidebarWidth = 260.0
    @AppStorage(Prefs.readingOriginal) private var showOriginal = false
    @AppStorage(Prefs.readingTextSize) private var textSize = 2
    @AppStorage(Prefs.language) private var language = "system"
    private let books = BookStore.shared
    private let reading = ReadingStore.shared

    var body: some View {
        UnifiedSplitView(sidebarVisible: $sidebarVisible, sidebarWidth: $sidebarWidth) {
            ReaderSidebar(state: state, family: family)
        } detail: {
            ReaderPage(state: state, family: family)
        } sidebarBar: {
            BarButton(symbol: "sidebar.left", help: L("Kenar çubuğu (⌃⌘S)", "Sidebar (⌃⌘S)")) { toggleSidebar() }
            BarButton(symbol: "chevron.left", help: L("Geri (⌘[)", "Back (⌘[)")) { state.goBack() }
                .disabled(!state.canGoBack).opacity(state.canGoBack ? 1 : 0.35)
            BarButton(symbol: "chevron.right", help: L("İleri (⌘])", "Forward (⌘])")) { state.goForward() }
                .disabled(!state.canGoForward).opacity(state.canGoForward ? 1 : 0.35)
        } detailBar: {
            ReaderTitleBar(state: state, family: family, textSize: $textSize, showOriginal: $showOriginal)
        }
        .frame(minWidth: 720, minHeight: 480)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface, backgroundKey: Prefs.chatBackground)
        .task(id: loadKey) { await load() }
        .background {
            Group {
                Button("") { toggleSidebar() }.keyboardShortcut("s", modifiers: [.command, .control])
                Button("") { state.goBack() }.keyboardShortcut("[", modifiers: .command)
                Button("") { state.goForward() }.keyboardShortcut("]", modifiers: .command)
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
    private var family: BookID.Family? {
        switch state.content {
        case .quote(let quote): quote.ref?.family ?? reading.plan?.book
        case .chapter(let family, _, _): family
        case .today(let family): family
        }
    }

    private var loadKey: String {
        "\(family?.rawValue ?? "")|\(family?.reading.rawValue ?? "")|\(books.states.description)|\(showOriginal)|\(language)|\(reading.plans.map(\.done))"
    }

    private func load() async {
        if let family {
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

    private func toggleSidebar() {
        withAnimation(.easeInOut(duration: 0.22)) { sidebarVisible.toggle() }
    }
}

// MARK: - Title bar

/// "Kur'an-ı Kerim / Bakara" like the chat's "Folder / Title", and on the right the Arabic, the text size and more.
private struct ReaderTitleBar: View {
    let state: ReaderState
    let family: BookID.Family?
    @Binding var textSize: Int
    @Binding var showOriginal: Bool
    private let books = BookStore.shared
    private let reading = ReadingStore.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            switch state.content {
            case .chapter(let id, let index, _):
                if let book = books.cached(id), book.chapters.indices.contains(index) {
                    Label(id.title, systemImage: "book.closed")
                        .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                    Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                    Text(verbatim: book.chapters[index].name).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                }
            case .today(let family):
                Label(L("Bugünkü okuma", "Today's reading"), systemImage: "book.pages")
                    .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                Text(verbatim: family.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
            case .quote:
                Text(L("Günün sözü", "Quote of the day")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
            HStack(spacing: BarButton.spacing) {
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
                        SettingsWindow.show(.quote, anchor: "quote.books")
                    }
                }
            }
        }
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
        case today(BookID.Family), quote, chapter(Int), verse(Int, Int)
    }

    /// Verses matching the search in the open book, found off the main thread a moment after typing stops.
    @State private var verseHits: [VerseHit] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SidebarSearchField(text: Binding(get: { state.query }, set: { state.query = $0 })) {
                if let first = matches.first, let family { state.go(.chapter(family, first, highlight: nil)) }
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
        case .chapter(let id, let index, _): id == family ? .chapter(index) : nil
        }
    }

    private func open(_ row: Row?) {
        switch row {
        case .today(let family): state.go(.today(family))
        case .quote: if let quote = DailyQuote.today(sources) { state.go(.quote(quote)) }
        case .chapter(let index): if let family { state.go(.chapter(family, index, highlight: nil)) }
        case .verse(let chapter, let verse): if let family { state.go(.chapter(family, chapter, highlight: verse...verse)) }
        case nil: break
        }
    }

    private var list: some View {
        List(selection: Binding(get: { selected }, set: { open($0) })) {
            if searching {
                if let book {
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
                }
            } else {
                if !reading.plans.isEmpty || DailyQuote.today(sources) != nil {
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
                    } header: { header(L("Bugün", "Today")) }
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
        .scrollIndicators(.never)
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
        let chapter = book.chapters[hit.chapter]
        let place = chapter.ref == nil ? "\(chapter.name) \(hit.verse)" : "\(chapter.name):\(hit.verse)"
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

    /// Which book: every downloaded one, and the way to Settings for more; the chat's footer line.
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Spacing.xs) {
                Menu {
                    ForEach(BookID.Family.allCases.filter { books.isInstalled($0.reading) }) { book in
                        Button(book.title) { state.go(.chapter(book, ReaderPlace.chapter(book), highlight: nil)) }
                    }
                    Divider()
                    Button(L("Kitapları yönet…", "Manage books…"), systemImage: "books.vertical") {
                        SettingsWindow.show(.quote, anchor: "quote.books")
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
            .frame(height: 38)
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
                    case .chapter(let id, let index, let highlight): chapterPage(id, index, highlight: highlight, proxy: proxy)
                    case .today(let family): todayPage(family)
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
            .scrollIndicators(.never)
            .onChange(of: pageKey) { proxy.scrollTo(pageKey, anchor: .top) }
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
            VStack(alignment: .leading, spacing: 0) {
                subheading(chapter.name, detail: L("bağlamıyla", "in context"))
                verses(chapter.verses.filter { (from...to).contains($0.n) }, chapter: index, highlight: ref.verses)
            }
        } else if books.isInstalled(id.reading) {
            ProgressView().controlSize(.small)
        } else {
            DownloadPrompt(id: id.reading, why: L("Bu ayeti öncesi ve sonrasıyla burada okumak için kitabı indir.",
                                          "Download the book to read this verse here with the verses around it."))
        }
    }

    @ViewBuilder
    private func chapterPage(_ id: BookID.Family, _ index: Int, highlight: ClosedRange<Int>?, proxy: ScrollViewProxy) -> some View {
        if let book, book.chapters.indices.contains(index) {
            let chapter = book.chapters[index]
            heading(chapter.name, detail: chapterDetail(book, chapter))
            verses(chapter.verses, chapter: index, highlight: highlight)
                .onAppear {
                    ReaderPlace.remember(id, index)
                    guard let first = highlight?.lowerBound else { return }
                    Task { @MainActor in proxy.scrollTo("v\(index):\(first)", anchor: UnitPoint(x: 0.5, y: 0.2)) }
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
                ForEach(ReaderPage.byChapter(items), id: \.chapter) { group in
                    let chapter = book.chapters[group.chapter]
                    subheading(chapter.name, detail: group.verses.first?.n == 1 ? chapterDetail(book, chapter) : nil)
                        .padding(.top, Theme.Spacing.xl + 4)
                    verses(group.verses, chapter: group.chapter, highlight: nil)
                }
                ChipButton(chip: StarterChip(title: reading.readToday(current) ? L("Bunu da okudum", "Done with this one too")
                                                                              : L("Bugünkünü okudum", "I've read today's"),
                                             symbol: "checkmark") {
                    readingAhead.remove(current)
                    reading.markRead(current)
                })
                    .padding(.top, Theme.Spacing.xl + 4)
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

    private func subheading(_ title: String, detail: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Text(verbatim: title).font(Theme.scaled(Theme.chatText * 1.2, weight: .semibold)).foregroundStyle(Theme.text)
            if let detail { Text(verbatim: detail).font(Theme.body).foregroundStyle(Theme.textMuted) }
        }
        .padding(.bottom, Theme.Spacing.m)
    }

    private func chapterDetail(_ book: Book, _ chapter: Book.Chapter) -> String {
        book.chapters.first?.ref == nil
            ? L("\(chapter.n). sure · \(chapter.verses.count) ayet", "Sura \(chapter.n) · \(chapter.verses.count) verses")
            : L("\(chapter.verses.count) ayet", "\(chapter.verses.count) verses")
    }

    /// Flowing paragraphs with small numbers; with the Arabic shown, each verse its own block, the Arabic first.
    @ViewBuilder
    private func verses(_ list: [Book.Verse], chapter: Int, highlight: ClosedRange<Int>?) -> some View {
        if let original, original.chapters.indices.contains(chapter) {
            let arabic = original.chapters[chapter].verses
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ForEach(list, id: \.n) { verse in
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        if let text = arabic.first(where: { $0.n == verse.n })?.t {
                            Text(verbatim: "\(text) \(ReaderPage.arabicNumber(verse.n))")
                                .font(Theme.scaled(size + 8)).foregroundStyle(Theme.text)
                                .lineSpacing(size * 0.5)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .environment(\.layoutDirection, .rightToLeft)
                        }
                        Text(ReaderPage.paragraph([verse], size: size, highlight: nil)).lineSpacing(size * 0.3)
                        footnotes([verse])
                    }
                    .padding(Theme.Spacing.m)
                    .background(highlight?.contains(verse.n) == true ? Theme.accent.opacity(0.10) : .clear,
                                in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .padding(.horizontal, -Theme.Spacing.m)
                    .id("v\(chapter):\(verse.n)")
                }
            }
            .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: size * 0.8) {
                ForEach(ReaderPage.paragraphs(list), id: \.first?.n) { group in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text(ReaderPage.paragraph(group, size: size, highlight: highlight))
                            .lineSpacing(size * 0.3)
                            .fixedSize(horizontal: false, vertical: true)
                        footnotes(group)
                    }
                    .id("v\(chapter):\(group.first?.n ?? 0)")
                    .background(alignment: .topLeading) {
                        ForEach(group.dropFirst(), id: \.n) { Color.clear.frame(width: 1, height: 1).id("v\(chapter):\($0.n)") }
                    }
                }
            }
            .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func footnotes(_ list: [Book.Verse]) -> some View {
        let notes = list.compactMap { verse in verse.f.flatMap { $0.isEmpty ? nil : "\(verse.n). \($0)" } }
        if !notes.isEmpty {
            Text(verbatim: notes.joined(separator: "\n")).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.leading, Theme.Spacing.m)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.hairline).frame(width: 2) }
        }
    }

    /// A paragraph of verses: each number small and raised before its verse, a highlighted verse tinted.
    static func paragraph(_ verses: [Book.Verse], size: CGFloat, highlight: ClosedRange<Int>?) -> AttributedString {
        var text = AttributedString()
        for (index, verse) in verses.enumerated() {
            var number = AttributedString((index == 0 ? "" : "  ") + "\(verse.n)\u{2009}")
            number.font = Theme.scaled(size * 0.66, weight: .semibold)
            number.foregroundColor = Theme.textMuted
            number.baselineOffset = size * 0.3
            // Some published texts carry double spaces; one is enough on the page.
            var body = AttributedString(verse.t.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " "))
            body.font = Theme.scaled(size)
            body.foregroundColor = Theme.text
            if highlight?.contains(verse.n) == true { body.backgroundColor = Theme.accent.opacity(0.16) }
            text += number + body
        }
        return text
    }

    /// Verses grouped into paragraphs of about 700 characters, never splitting a verse.
    static func paragraphs(_ verses: [Book.Verse]) -> [[Book.Verse]] {
        var result: [[Book.Verse]] = []
        var current: [Book.Verse] = []
        var length = 0
        for verse in verses {
            current.append(verse)
            length += verse.t.count
            if length >= 700 || current.count >= 6 {
                result.append(current)
                current = []
                length = 0
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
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

    /// The verse number in Arabic digits inside the end-of-verse marks, as printed in a mushaf: ﴿٢٥٥﴾.
    static func arabicNumber(_ number: Int) -> String {
        let digits = String(number).compactMap { digit -> Character? in
            guard let value = digit.wholeNumberValue, let arabic = UnicodeScalar(0x0660 + value) else { return nil }
            return Character(arabic)
        }
        return "\u{FD3F}\(String(digits))\u{FD3E}"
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
