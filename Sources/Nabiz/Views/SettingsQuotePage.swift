// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Settings → Quote of the day: whether it shows, and where its quotes come from (any number of religions).
struct QuotePage: View {
    @AppStorage(Prefs.showQuote) private var show = false
    @AppStorage(Prefs.quoteSources) private var stored = "world"

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .quote) }
            SettingsSection("quote.main") {
                Toggle(L("Panelde göster", "Show in the panel"), isOn: $show)
                if show, let quote = DailyQuote.today(stored) {
                    LabeledContent(L("Bugün", "Today")) {
                        Text(verbatim: "\(quote.text) — \(quote.who)").foregroundStyle(Theme.textMuted)
                            .lineLimit(1).truncationMode(.middle)
                            .help(quote.copyText)
                    }
                }
            } footer: {
                Footnote(L("Her gün yeni bir söz, gün boyu aynı kalır. Sözlere tıklayınca tamamı açılır; ayetler okuma penceresinde açılır. Hepsi Nabız'ın içinde, internete bağlanmaz.",
                           "A new quote each day that stays all day. Click a saying to see all of it; a verse opens in a reading window. They all ship with Nabız; nothing is fetched."))
            }
            SettingsSection("quote.sources") {
                sourceRow(.world)
                ForEach(QuoteSource.religions) { sourceRow($0) }
            } header: {
                SectionTitle(L("Kaynaklar", "Sources"))
            } footer: {
                Footnote(L("Birden fazlasını seçebilirsin; seçtiklerin günden güne sırayla gelir. Hiçbiri seçili değilse söz görünmez. Kutsal metinlerin çevirileri Nabız'ındır ya da telifi bitmiş çevirilerdir; \"Bağlamıyla oku\" bölümün tamamını tarayıcıda açar.",
                           "Pick as many as you like; they take turns day by day. With none picked, no quote shows. Scripture is in Nabız's own renderings or public-domain ones; \"Read in context\" opens the whole chapter in your browser."))
            }
            .disabled(!show)
            BooksSection()
            ReadingPlanSection()
        }
        .formStyle(.grouped)
    }

    private func sourceRow(_ source: QuoteSource) -> some View {
        Toggle(isOn: Binding(get: { DailyQuote.sources(stored).contains(source) }, set: { set(source, $0) })) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: source.title)
                Text(verbatim: "\(source.books) · \(L("\(DailyQuote.count(source)) söz", "\(DailyQuote.count(source)) quotes"))")
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
        }
    }

    private func set(_ source: QuoteSource, _ on: Bool) {
        var list = DailyQuote.sources(stored).filter { $0 != source }
        if on { list.append(source) }
        stored = QuoteSource.allCases.filter(list.contains).map(\.rawValue).joined(separator: ",")
    }
}

/// The books to download, each with Download or Remove: Settings → Quote, and Komuta's reading page in a sheet.
struct BooksSection: View {
    var body: some View {
    SettingsSection("quote.books") {
        ForEach(BookID.allCases) { BookRow(id: $0) }
    } header: {
        SectionTitle(L("Kitaplar", "Books"))
    } footer: {
        Footnote(L("İstediğin kitabı indir: ayetler öncesi ve sonrasıyla okuma penceresinde açılır, okuma planı da onunla çalışır. Kitaplar Nabız'ın GitHub sayfasından iner, yalnızca dosya istenir; bozuk ya da değiştirilmiş bir dosya açılmaz. İndikten sonra internet gerekmez. Yalnızca serbestçe paylaşılabilen çeviriler var.",
                   "Download the books you want: verses then open in the reading window with the verses around them, and the reading plan uses them. They come from Nabız's GitHub page, and only the file is asked for; a damaged or changed file is never opened. After that, no internet is needed. Only translations that may be shared freely are offered."))
    }
    }
}

/// The books and the reading plans over Komuta, so managing them doesn't send you to Settings.
struct KomutaBooksSheet: View {
    var body: some View {
        KomutaFormSheet(title: L("Kitaplar ve okuma planı", "Books and reading plan"), height: 620) {
            Form {
                BooksSection()
                ReadingPlanSection()
            }
            .formStyle(.grouped)
        }
    }
}

/// A book: what it is, who made it, its size, and Download or Remove.
private struct BookRow: View {
    let id: BookID
    private let store = BookStore.shared

    var body: some View {
        LabeledContent {
            if store.isInstalled(id) {
                Button(L("Sil", "Remove")) { store.remove(id) }
            } else {
                BookDownloadButton(id: id, compact: true)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: id.title)
                Text(verbatim: "\(id.credit) · \(Format.bytes(UInt64(id.size)))").font(Theme.small).foregroundStyle(Theme.textMuted)
            }
        }
    }
}

/// Start a plan (which book, in how many days), see how far you are, read today's, remind, show the Arabic.
private struct ReadingPlanSection: View {
    @AppStorage(Prefs.readingRemind) private var remind = false
    @AppStorage(Prefs.readingRemindHour) private var hour = 20
    @AppStorage(Prefs.readingOriginal) private var original = false
    @AppStorage(Prefs.showReading) private var showInPanel = true
    @State private var family: BookID.Family = .quran
    @State private var days = 30
    @State private var stopping: BookID.Family?
    private let reading = ReadingStore.shared
    private let books = BookStore.shared

    /// The books without a plan yet; a new plan is started for one of them.
    private var free: [BookID.Family] { BookID.Family.allCases.filter { reading.plan($0) == nil } }

    var body: some View {
        SettingsSection("quote.reading") {
            // One row per book you're reading: where you are, Read and End.
            ForEach(reading.plans.compactMap(\.book)) { book in
                LabeledContent {
                    HStack(spacing: Theme.Spacing.m) {
                        Text(verbatim: reading.label(book).isEmpty ? reading.progress(book) : "\(reading.progress(book)) · \(reading.label(book))")
                            .foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
                        Button(L("Oku", "Read")) { ReaderWindow.show(.today(book)) }
                            .disabled(reading.plan(book)?.finished ?? true)
                        Button(L("Bitir…", "End…")) { stopping = book }
                    }
                } label: {
                    Text(verbatim: book.title)
                }
            }
            if !free.isEmpty {
                Picker(reading.plans.isEmpty ? L("Kitap", "Book") : L("Yeni plan", "New plan"), selection: $family) {
                    ForEach(free) { Text(verbatim: $0.title).tag($0) }
                }
                Picker(L("Süre", "Length"), selection: $days) {
                    ForEach(ReadingStore.lengths, id: \.self) { Text(L("\($0) gün", "\($0) days")).tag($0) }
                }
                HStack {
                    if !books.isInstalled(family.reading) { BookDownloadButton(id: family.reading) }
                    Spacer()
                    Button(L("Başlat", "Start")) { reading.start(family, days: days) }
                        .disabled(!books.isInstalled(family.reading) || !free.contains(family))
                }
            }
            Toggle(L("Panelde göster", "Show in the panel"), isOn: $showInPanel)
            Toggle(L("Okumadığım günler hatırlat", "Remind me on days I haven't read"), isOn: $remind)
                .onChange(of: remind) {
                    if remind { Notifier.shared.requestPermission(keepSetting: true) }
                    reading.scheduleReminder()
                }
            if remind {
                Picker(L("Saat", "Time"), selection: $hour) {
                    ForEach(6..<24, id: \.self) { Text(verbatim: String(format: "%02d:00", $0)).tag($0) }
                }
                .onChange(of: hour) { reading.scheduleReminder() }
            }
            Toggle(L("Kur'an'da Arapça aslını da göster", "Show the Quran's Arabic too"), isOn: $original)
                .disabled(!books.isInstalled(.quranAR))
                .help(books.isInstalled(.quranAR) ? "" : L("Önce Arapça aslını indir.", "Download the Arabic first."))
        } header: {
            SectionTitle(L("Okuma planı", "Reading plan"))
        } footer: {
            Footnote(L("Her kitap için ayrı plan başlatabilirsin; Kur'an, Tevrat ve İncil'i aynı anda okuyabilirsin. Kitap seçtiğin gün sayısına eşit parçalara bölünür; bir gün kaçırırsan kaldığın yerden devam eder. Panelde her kitabın bugünkü okuması bir satırda görünür, okuyunca ertesi güne kadar gizlenir; başlatıcıda \"oku\" yaz.",
                       "Start a plan for each book you like, and read the Quran, the Tevrat and the İncil side by side. A book is split into as many equal parts as the days you pick; miss a day and you go on where you left off. The panel shows each book's reading on its own row until you've read it that day; type \"read\" in the launcher."))
        }
        .onAppear { if let first = free.first, !free.contains(family) { family = first } }
        .onChange(of: reading.plans) { if let first = free.first, !free.contains(family) { family = first } }
        .confirmationDialog(L("\(stopping?.title ?? "") planı bitirilsin mi?", "End the \(stopping?.title ?? "") plan?"),
                            isPresented: Binding(get: { stopping != nil }, set: { if !$0 { stopping = nil } })) {
            Button(L("Planı bitir", "End the plan"), role: .destructive) {
                if let stopping { reading.stop(stopping) }
                stopping = nil
            }
        } message: {
            Text(L("\(stopping.flatMap { reading.plan($0)?.done } ?? 0) günlük ilerleme silinir. Kitap indirilmiş olarak kalır.",
                   "\(stopping.flatMap { reading.plan($0)?.done } ?? 0) days of progress are cleared. The book stays downloaded."))
        }
        .task(id: reading.plans) { await reading.refresh() }
    }
}
