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
            SettingsSection("quote.books") {
                ForEach(BookID.allCases) { BookRow(id: $0) }
            } header: {
                SectionTitle(L("Kitaplar", "Books"))
            } footer: {
                Footnote(L("İstediğin kitabı indir: ayetler öncesi ve sonrasıyla okuma penceresinde açılır, okuma planı da onunla çalışır. Kitaplar Nabız'ın GitHub sayfasından iner, yalnızca dosya istenir; bozuk ya da değiştirilmiş bir dosya açılmaz. İndikten sonra internet gerekmez. Yalnızca serbestçe paylaşılabilen çeviriler var.",
                           "Download the books you want: verses then open in the reading window with the verses around them, and the reading plan uses them. They come from Nabız's GitHub page, and only the file is asked for; a damaged or changed file is never opened. After that, no internet is needed. Only translations that may be shared freely are offered."))
            }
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

/// A book: what it is, who made it, its size, and Download or Remove.
private struct BookRow: View {
    let id: BookID
    private let store = BookStore.shared

    var body: some View {
        LabeledContent {
            if store.isInstalled(id) {
                Button(L("Sil", "Remove")) { store.remove(id) }
            } else {
                BookDownloadButton(id: id)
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
    @State private var family: BookID.Family = .quran
    @State private var days = 30
    @State private var confirmStop = false
    private let reading = ReadingStore.shared
    private let books = BookStore.shared

    var body: some View {
        SettingsSection("quote.reading") {
            if let plan = reading.plan, let current = reading.family {
                LabeledContent(current.title) {
                    Text(verbatim: reading.label.isEmpty ? reading.progress : "\(reading.progress) · \(reading.label)")
                        .foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
                }
                HStack {
                    Button(L("Bugünküleri oku", "Read today's")) { ReaderWindow.show(.today) }
                        .disabled(plan.finished)
                    Spacer()
                    Button(L("Planı bitir…", "End the plan…"), role: .destructive) { confirmStop = true }
                }
                .confirmationDialog(L("Okuma planı bitirilsin mi?", "End the reading plan?"), isPresented: $confirmStop) {
                    Button(L("Planı bitir", "End the plan"), role: .destructive) { reading.stop() }
                } message: {
                    Text(L("\(plan.done) günlük ilerleme silinir. Kitap indirilmiş olarak kalır.",
                           "\(plan.done) days of progress are cleared. The book stays downloaded."))
                }
            } else {
                Picker(L("Kitap", "Book"), selection: $family) {
                    ForEach(BookID.Family.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                Picker(L("Süre", "Length"), selection: $days) {
                    ForEach(ReadingStore.lengths, id: \.self) { Text(L("\($0) gün", "\($0) days")).tag($0) }
                }
                HStack {
                    if !books.isInstalled(family.reading) { BookDownloadButton(id: family.reading) }
                    Spacer()
                    Button(L("Başlat", "Start")) { reading.start(family, days: days) }
                        .disabled(!books.isInstalled(family.reading))
                }
            }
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
            Footnote(L("Kitap seçtiğin gün sayısına eşit parçalara bölünür. Her gün bir parça okursun; bir gün kaçırırsan kaldığın yerden devam eder. Panelde \"Bugünkü okuma\" satırı görünür; başlatıcıda \"oku\" yaz.",
                       "The book is split into as many equal parts as the days you pick. You read one a day; miss a day and you go on where you left off. The panel shows a \"Today's reading\" row; type \"read\" in the launcher."))
        }
        .task(id: reading.plan) { await reading.refresh() }
    }
}
