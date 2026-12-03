// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// PDF and picture tools in the launcher. Files come from Finder (right-click → Services → "Edit with Nabız"), the
/// file shelf, a file row's ⌘K or files copied with ⌘C; their name sits in the field and the text picks a tool:
/// "merge", "smaller", a page list ("1-3, 5") or a size ("50%", "1200", "800x600").
extension LauncherModel {
    /// Opens the launcher on these files with their tools.
    static func openFileTools(_ urls: [URL]) {
        let selection = FileTools.Selection(urls)
        guard !selection.isEmpty else {
            Monitor.panelActions.flash(L("PDF ya da görsel seç", "Choose a PDF or a picture"))
            return
        }
        LauncherPanel.shared.show(.all)
        LauncherPanel.shared.model.enterArgument(.files(selection.all))
    }

    /// Files copied in Finder (⌘C), else the ones on the file shelf.
    static var filesAtHand: [URL] {
        let copied = (NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let usable = FileTools.Selection(copied)
        if !usable.isEmpty { return usable.all }
        return FileTools.Selection(FileShelf.shared.files).all
    }

    /// "pdf", "görsel", "image", "resim": tools for the files at hand, or how to bring some.
    func fileEntrySections(_ query: String) -> [LauncherSection] {
        let word = Fuzzy.fold(query.trimmingCharacters(in: .whitespaces))
        let words = ["pdf", "gorsel", "gorseller", "image", "images", "resim", "foto", "photo", "dosya araclari", "file tools"]
        guard words.contains(word) else { return [] }
        let files = Self.filesAtHand
        let selection = FileTools.Selection(files)
        let item: LauncherItem
        if selection.isEmpty {
            item = LauncherItem(id: "files:how", icon: .symbol("doc.badge.gearshape"), title: L("PDF ve görsel araçları", "PDF and picture tools"),
                                subtitle: L("Finder'da dosyaları seç ve ⌘C, ya da sağ tık → Hizmetler → Nabız ile düzenle",
                                            "Select files in Finder and press ⌘C, or right-click → Services → Edit with Nabız"),
                                primaryTitle: L("Tamam", "OK"),
                                primary: { Monitor.panelActions.flash(L("Önce Finder'da dosyaları kopyala", "Copy files in Finder first")) },
                                remember: false)
        } else {
            item = LauncherItem(id: "files:open", icon: .app(selection.all[0].path), title: L("Araçlar: \(selection.title)", "Tools: \(selection.title)"),
                                subtitle: L("kopyalanan dosyalar", "the copied files"), primaryTitle: L("Aç", "Open"),
                                primary: { [weak self] in self?.enterArgument(.files(selection.all)) }, remember: false)
        }
        return [LauncherSection(id: "filetools", title: L("Dosya araçları", "File tools"), items: [item])]
    }

    // MARK: Rows

    /// The tools for these files, the ones the text asks for first.
    func fileToolSections(_ selection: FileTools.Selection, query: String) -> [LauncherSection] {
        var sections: [LauncherSection] = []
        let query = query.trimmingCharacters(in: .whitespaces)

        // Page numbers typed: keep or remove them, for one PDF.
        if selection.pdfs.count == 1, let count = FileFacts.pdf(selection.pdfs[0])?.pages,
           let pages = FileTools.pages(query, count: count) {
            sections.append(LauncherSection(id: "ft-pages", title: L("Sayfalar", "Pages"), items: pageRows(selection.pdfs[0], pages: pages, count: count)))
        }
        // A size typed: resize the pictures to it.
        if !selection.images.isEmpty, let size = ImageTools.Resize.parse(query) {
            sections.append(LauncherSection(id: "ft-size", title: L("Boyut", "Size"), items: [resizeRow(selection.images, size)]))
        }
        if !sections.isEmpty { return sections }

        func matching(_ rows: [(LauncherItem, String)]) -> [LauncherItem] {
            guard !query.isEmpty else { return rows.map(\.0) }
            return rows.filter { Fuzzy.contains(query, $0.0.title + " " + $0.1) }.map(\.0)
        }
        if !selection.pdfs.isEmpty {
            let rows = matching(pdfRows(selection))
            if !rows.isEmpty { sections.append(LauncherSection(id: "ft-pdf", title: "PDF", items: rows)) }
        }
        if !selection.images.isEmpty {
            ImageTools.warmUpTextReader()
            let rows = matching(imageRows(selection))
            if !rows.isEmpty { sections.append(LauncherSection(id: "ft-image", title: L("Görsel", "Picture"), items: rows)) }
        }
        if sections.isEmpty {
            sections.append(LauncherSection(id: "ft-none", title: selection.title, items: [
                LauncherItem(id: "ft:none", icon: .symbol("questionmark.circle"), title: L("Bu adla bir araç yok", "No tool by that name"),
                             subtitle: L("sayfa (1-3) ya da boyut (%50, 1200) da yazabilirsin", "you can also type pages (1-3) or a size (50%, 1200)"),
                             primaryTitle: L("Tamam", "OK"), primary: {}, remember: false),
            ]))
        }
        return sections
    }

    private func row(_ id: String, _ symbol: String, _ title: String, _ subtitle: String?, action: @escaping @MainActor () -> Void) -> LauncherItem {
        LauncherItem(id: "ft:\(id)", icon: .symbol(symbol), title: title, subtitle: subtitle, primaryTitle: L("Yap", "Do it"),
                     primary: action, remember: false)
    }

    /// "rapor.pdf" or "3 PDFs", for subtitles.
    private func count(_ urls: [URL], one: String, many: (Int) -> String) -> String {
        urls.count == 1 ? urls[0].lastPathComponent : many(urls.count)
    }

    private func pdfRows(_ selection: FileTools.Selection) -> [(LauncherItem, String)] {
        let pdfs = selection.pdfs
        let facts = pdfs.compactMap(FileFacts.pdf)
        let locked = pdfs.filter { FileFacts.pdf($0)?.locked == true }
        let open = pdfs.filter { FileFacts.pdf($0)?.locked == false }
        var rows: [(LauncherItem, String)] = []
        let names = count(pdfs, one: "", many: { L("\($0) PDF", "\($0) PDFs") })

        if !locked.isEmpty {
            rows.append((row("unlock", "lock.open", L("Şifresini kaldır…", "Remove the password…"),
                             count(locked, one: "", many: { L("\($0) şifreli PDF", "\($0) locked PDFs") })) { [weak self] in
                self?.close()
                FileJobs.unlock(locked)
            }, "unlock password şifre kilit"))
        }
        guard !open.isEmpty else { return rows }

        if selection.all.count >= 2 {
            let mixed = !selection.images.isEmpty
            let inputs = selection.all.filter { !locked.contains($0) }
            rows.append((row("merge", "doc.on.doc", mixed ? L("Tek PDF'te birleştir", "Merge into one PDF") : L("PDF'leri birleştir", "Merge the PDFs"),
                             L("\(inputs.count) dosya, ad sırasıyla", "\(inputs.count) files, in name order")) { [weak self] in
                self?.close()
                FileJobs.merge(inputs)
            }, "merge combine join birleştir tek"))
        }
        let total = facts.map(\.size).reduce(0, +)
        rows.append((row("pdf-compress", "arrow.down.right.and.arrow.up.left", L("Küçült", "Make smaller"),
                         L("içindeki görseller ekran kalitesine · \(FileTools.bytes(total))", "pictures inside at screen quality · \(FileTools.bytes(total))")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Küçültülüyor", "Making it smaller"), work: FileJobs.compressPDF)
        }, "compress smaller shrink reduce küçült sıkıştır boyut"))

        if open.count == 1, let pages = FileFacts.pdf(open[0])?.pages {
            if pages > 1 {
                rows.append((row("split", "rectangle.split.3x1", L("Her sayfayı ayrı PDF yap", "Split into single pages"),
                                 L("\(pages) sayfa, bir klasöre", "\(pages) pages, into a folder")) { [weak self] in
                    self?.close()
                    FileJobs.run(open, label: L("Bölünüyor", "Splitting"), work: FileJobs.split)
                }, "split pages böl ayır sayfa"))
                rows.append((row("pages-hint", "number", L("Sayfa seç ya da sil", "Pick or remove pages"),
                                 L("numaralarını yaz: 1-3, 5 · son", "type the numbers: 1-3, 5 · last")) {
                    Monitor.panelActions.flash(L("Sayfa numaralarını yaz, örneğin 1-3, 5", "Type the page numbers, like 1-3, 5"))
                }, "pages extract delete remove sayfa seç sil çıkar"))
                rows.append((row("reverse", "arrow.up.arrow.down", L("Sayfa sırasını ters çevir", "Reverse the page order"), names) { [weak self] in
                    self?.close()
                    FileJobs.run(open, label: L("Çevriliyor", "Reversing"), work: FileJobs.reversePDF)
                }, "reverse order ters sıra"))
            }
        }
        rows.append((row("pdf-right", "rotate.right", L("Sağa döndür", "Rotate right"), names) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotatePDF($0, by: 90) })
        }, "rotate turn döndür çevir"))
        rows.append((row("pdf-left", "rotate.left", L("Sola döndür", "Rotate left"), names) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotatePDF($0, by: 270) })
        }, "rotate turn döndür çevir"))
        var text = row("text", "text.quote", L("Metnini kopyala", "Copy its text"), L("⌘↩ metin dosyası olarak kaydeder", "⌘↩ saves it as a text file")) { [weak self] in
            self?.close()
            FileJobs.copyText(open, read: PDFTools.text)
        }
        text.secondaryTitle = L("Kaydet", "Save")
        text.secondary = { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Metin çıkarılıyor", "Reading the text"), work: FileJobs.saveText)
        }
        rows.append((text, "text copy metin kopyala ocr txt"))
        rows.append((row("pdf-png", "photo.on.rectangle", L("Sayfaları PNG yap", "Pages to PNG"),
                         L("her sayfa bir görsel, bir klasöre", "each page a picture, into a folder")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Görsele çevriliyor", "Making pictures"), work: FileJobs.pdfImages)
        }, "png image jpg görsel resim"))
        rows.append((row("protect", "lock", L("Şifre koy…", "Add a password…"), L("açmak için şifre sorar", "asks for it to open")) { [weak self] in
            self?.close()
            FileJobs.protect(open)
        }, "password lock protect encrypt şifre kilit"))
        let details = open.count == 1 ? PDFTools.metadata(open[0]) : []
        rows.append((row("pdf-clean", "eye.slash", L("Gizli bilgileri sil", "Remove hidden details"),
                         details.isEmpty ? L("başlık, yazar, hazırlayan uygulama", "title, author, the app that made it")
                                         : details.prefix(3).joined(separator: " · ")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Temizleniyor", "Cleaning"), work: FileJobs.cleanPDF)
        }, "metadata author clean privacy gizli bilgi yazar temizle"))
        return rows
    }

    private func pageRows(_ pdf: URL, pages: [Int], count: Int) -> [LauncherItem] {
        let label = FileTools.pageLabel(pages)
        var rows = [row("keep", "doc.badge.plus", L("Sayfa \(label) ayrı PDF olsun", "Pages \(label) as a new PDF"),
                        L("\(pages.count) sayfa · \(pdf.lastPathComponent)", "\(pages.count) pages · \(pdf.lastPathComponent)")) { [weak self] in
            self?.close()
            FileJobs.run([pdf], label: L("Ayrılıyor", "Extracting"), work: { try FileJobs.keepPages($0, pages) })
        }]
        if pages.count < count {
            rows.append(row("remove", "minus.circle", L("Sayfa \(label) çıkarılmış kopya", "A copy without pages \(label)"),
                            L("\(count - pages.count) sayfa kalır", "\(count - pages.count) pages left")) { [weak self] in
                self?.close()
                FileJobs.run([pdf], label: L("Sayfalar siliniyor", "Removing pages"), work: { try FileJobs.removePages($0, pages) })
            })
        }
        return rows
    }

    private func imageRows(_ selection: FileTools.Selection) -> [(LauncherItem, String)] {
        let images = selection.images
        var rows: [(LauncherItem, String)] = []
        let names = count(images, one: "", many: { L("\($0) görsel", "\($0) pictures") })
        let infos = images.compactMap(FileFacts.image)

        // Several pictures are often wanted as one PDF; for a single one it's a rarer wish, so it goes last.
        let toPDF: (LauncherItem, String)? = selection.pdfs.isEmpty
            ? (row("to-pdf", "doc.richtext", images.count == 1 ? L("PDF yap", "Make a PDF") : L("Tek PDF yap", "Make one PDF"),
                   images.count == 1 ? names : L("\(images.count) görsel, ad sırasıyla", "\(images.count) pictures, in name order")) { [weak self] in
                self?.close()
                FileJobs.merge(images)
            }, "pdf merge birleştir")
            : nil
        let total = images.map(FileTools.size).reduce(0, +)
        let target = Set(images.map(ImageTools.compressedFormat)).map(\.title).sorted().joined(separator: ", ")
        rows.append((row("img-compress", "arrow.down.right.and.arrow.up.left", L("Küçült", "Make smaller"),
                         L("\(target) · konum ve kamera bilgisi silinir · \(FileTools.bytes(total))",
                           "\(target) · location and camera details removed · \(FileTools.bytes(total))")) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Küçültülüyor", "Making them smaller"), work: FileJobs.compressImage)
        }, "compress smaller shrink optimize küçült sıkıştır"))
        if images.count > 1, let toPDF { rows.append(toPDF) }

        let own = Set(images.compactMap(ImageTools.Format.of))
        for format in ImageTools.Format.allCases where format.isWritable && !(own.count == 1 && own.contains(format)) {
            let suffix = switch format {
            case .png: L("PNG'ye çevir", "Convert to PNG")
            case .jpeg: L("JPEG'e çevir", "Convert to JPEG")
            case .heic: L("HEIC'e çevir", "Convert to HEIC")
            case .avif: L("AVIF'e çevir", "Convert to AVIF")
            case .tiff: L("TIFF'e çevir", "Convert to TIFF")
            }
            let note = switch format {
            case .jpeg: L("her yerde açılır", "opens everywhere")
            case .png: L("kayıpsız, saydamlık kalır", "lossless, keeps transparency")
            case .heic: L("iPhone biçimi, küçük", "the iPhone format, small")
            case .avif: L("web için en küçük", "smallest for the web")
            case .tiff: L("baskı için, kayıpsız", "for print, lossless")
            }
            rows.append((row("to-\(format.rawValue)", "arrow.triangle.2.circlepath", suffix, note) { [weak self] in
                self?.close()
                FileJobs.run(images, label: L("Çevriliyor", "Converting"), work: { try FileJobs.convert($0, to: format) })
            }, "convert format çevir dönüştür \(format.rawValue) \(format.fileExtension)"))
        }

        let biggest = infos.map { max($0.width, $0.height) }.max() ?? 0
        let sizeNote = infos.count == 1 ? "\(infos[0].width)×\(infos[0].height)" : names
        rows.append((resizeRow(images, .percent(50)), "resize scale half boyut küçült yarı"))
        for side in [1920, 1280] where side < biggest {
            rows.append((resizeRow(images, .longSide(side)), "resize width boyut genişlik px"))
        }
        rows.append((row("size-hint", "arrow.up.left.and.arrow.down.right", L("Başka bir boyut", "Another size"),
                         L("yaz: %30, 800 ya da 1200x800 · şimdi \(sizeNote)", "type: 30%, 800 or 1200x800 · now \(sizeNote)")) {
            Monitor.panelActions.flash(L("Boyutu yaz: %30, 800 ya da 1200x800", "Type the size: 30%, 800 or 1200x800"))
        }, "resize size boyut ölçü"))

        let located = infos.filter(\.hasLocation).count
        let camera = infos.filter(\.hasCameraDetails).count
        var found: [String] = []
        if located > 0 { found.append(images.count == 1 ? L("konum var", "has its location") : L("\(located) tanesinde konum var", "\(located) with a location")) }
        if camera > 0 { found.append(L("kamera ve tarih bilgisi var", "has camera and date details")) }
        rows.append((row("img-clean", "location.slash", L("Konum ve kamera bilgisini sil", "Remove location and camera details"),
                         found.isEmpty ? L("kalite düşmez", "no quality lost") : found.joined(separator: " · ")) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Temizleniyor", "Cleaning"), work: FileJobs.cleanImage)
        }, "exif gps metadata location privacy konum gizli bilgi temizle"))

        rows.append((row("img-right", "rotate.right", L("Sağa döndür", "Rotate right"), names) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotateImage($0, by: 90) })
        }, "rotate turn döndür çevir"))
        rows.append((row("img-left", "rotate.left", L("Sola döndür", "Rotate left"), names) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotateImage($0, by: 270) })
        }, "rotate turn döndür çevir"))
        rows.append((row("cutout", "person.crop.rectangle", L("Arka planı kaldır", "Remove the background"),
                         L("saydam PNG, bu Mac'te", "transparent PNG, on this Mac")) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Arka plan kaldırılıyor", "Removing the background"), work: FileJobs.removeBackground)
        }, "background remove cutout arka plan dekupe saydam"))
        rows.append((row("ocr", "text.viewfinder", L("İçindeki metni kopyala", "Copy the text in it"), L("Türkçe ve İngilizce", "Turkish and English")) { [weak self] in
            self?.close()
            FileJobs.copyText(images, read: ImageTools.recognizeText)
        }, "ocr text read metin oku yazı"))
        if images.count == 1 {
            rows.append((row("icon", "app.badge", L("Uygulama ikonu yap", "Make an app icon"),
                             L(".icns, favicon ve 1024 px PNG", ".icns, favicon and a 1024 px PNG")) { [weak self] in
                self?.close()
                FileJobs.run(images, label: L("İkon hazırlanıyor", "Making the icon"), work: FileJobs.appIcon)
            }, "icon icns favicon ikon uygulama app"))
        }
        if images.count == 1, let toPDF { rows.append(toPDF) }
        return rows
    }

    private func resizeRow(_ images: [URL], _ size: ImageTools.Resize) -> LauncherItem {
        let title: String = switch size {
        case .percent(let value): L("%\(value) küçült", "Shrink to \(value)%")
        case .longSide(let value): L("En uzun kenar \(value) px", "Longest side \(value) px")
        case .box(let width, let height): L("\(width)×\(height) içine sığdır", "Fit in \(width)×\(height)")
        }
        let subtitle = images.count == 1
            ? FileFacts.image(images[0]).map { info -> String in
                let long = size.longSide(for: info.width, info.height)
                let scale = Double(long) / Double(max(1, max(info.width, info.height)))
                return "\(info.width)×\(info.height) → \(Int((Double(info.width) * scale).rounded()))×\(Int((Double(info.height) * scale).rounded()))"
            }
            : L("\(images.count) görsel, aynı biçimde", "\(images.count) pictures, same format")
        return row("resize-\(size.label)", "arrow.down.left.and.arrow.up.right", title, subtitle) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Boyutlandırılıyor", "Resizing"), work: { try FileJobs.resize($0, to: size) })
        }
    }

    // MARK: ⌘K on a file row

    func fileToolAction(for url: URL, group: String) -> LauncherAction? {
        guard !FileTools.Selection([url]).isEmpty else { return nil }
        return LauncherAction(id: "fileTools", title: url.pathExtension.lowercased() == "pdf" ? L("PDF araçları…", "PDF tools…") : L("Görsel araçları…", "Picture tools…"),
                              symbol: "wand.and.stars", group: group) { [weak self] in
            self?.paletteOpen = false
            self?.enterArgument(.files([url]))
        }
    }
}

/// What the rows need to know about a file (pages, locked, size), read once per file version: the rows are built again
/// on every key typed.
@MainActor
enum FileFacts {
    struct PDF {
        let pages: Int
        let locked: Bool
        let size: Int64
    }

    private static var pdfs: [String: (Date, PDF)] = [:]
    private static var images: [String: (Date, ImageTools.Info)] = [:]

    private static func modified(_ url: URL) -> Date {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
    }

    static func pdf(_ url: URL) -> PDF? {
        let date = modified(url)
        if let kept = pdfs[url.path], kept.0 == date { return kept.1 }
        guard let document = try? PDFTools.open(url) else { return nil }
        let facts = PDF(pages: document.pageCount, locked: document.isLocked, size: FileTools.size(url))
        pdfs[url.path] = (date, facts)
        return facts
    }

    static func image(_ url: URL) -> ImageTools.Info? {
        let date = modified(url)
        if let kept = images[url.path], kept.0 == date { return kept.1 }
        guard let info = ImageTools.info(url) else { return nil }
        images[url.path] = (date, info)
        return info
    }
}

/// Runs a tool off the main thread, then shows the new files in Finder and says how it went in the menu bar
/// (a notification too when it took a while).
@MainActor
enum FileJobs {
    /// What one file turned into, and a word about it ("−62% · 4 MB → 1.5 MB").
    struct Made: Sendable {
        var outputs: [URL]
        var note: String?
    }

    static func run(_ inputs: [URL], label: String, work: @escaping @Sendable (URL) throws -> Made) {
        Monitor.panelActions.flash(label + "…")
        let started = Date()
        Task {
            let results = await Task.detached(priority: .userInitiated) { () -> [Result<Made, Error>] in
                inputs.map { input in Result { try work(input) } }
            }.value
            finish(results, started: started, label: label)
        }
    }

    private static func finish(_ results: [Result<Made, Error>], started: Date, label: String) {
        let made = results.compactMap { try? $0.get() }
        let failures = results.compactMap { result -> String? in
            if case .failure(let error) = result { return error.localizedDescription }
            return nil
        }
        let outputs = made.flatMap(\.outputs)
        let message: String
        if made.isEmpty {
            message = failures.first ?? L("Olmadı", "It didn't work")
        } else if failures.isEmpty {
            message = made.count == 1 ? (made[0].note ?? L("Hazır", "Done")) : L("\(made.count) dosya hazır", "\(made.count) files done")
        } else {
            message = L("\(made.count) hazır, \(failures.count) olmadı: \(failures[0])", "\(made.count) done, \(failures.count) failed: \(failures[0])")
        }
        Monitor.panelActions.flash(message)
        if !outputs.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(outputs) }
        // Long jobs: the menu bar line may have been missed.
        if Date().timeIntervalSince(started) > 5 {
            Notifier.shared.post(id: "filetools-\(UUID().uuidString)", title: label, body: message, sound: false)
        }
    }

    // MARK: PDF

    static func merge(_ inputs: [URL]) {
        guard let first = inputs.first else { return }
        let output = FileTools.output(for: first, note: L("birleşik", "merged"), ext: "pdf")
        Monitor.panelActions.flash(L("Birleştiriliyor…", "Merging…"))
        let started = Date()
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Made, Error> in
                Result {
                    try PDFTools.merge(inputs, to: output)
                    return Made(outputs: [output], note: L("\(inputs.count) dosya birleşti", "\(inputs.count) files merged"))
                }
            }.value
            finish([result], started: started, label: L("Birleştir", "Merge"))
        }
    }

    nonisolated static func compressPDF(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("küçük", "smaller"))
        let sizes = try PDFTools.compress(input, to: output)
        return Made(outputs: [output], note: FileTools.saving(before: sizes.before, after: sizes.after))
    }

    nonisolated static func split(_ input: URL) throws -> Made {
        let name = input.deletingPathExtension().lastPathComponent
        let folder = FileTools.unique(L("\(name) sayfalar", "\(name) pages"), nil, in: FileTools.folder(for: input))
        let pages = try PDFTools.split(input, into: folder, base: name)
        return Made(outputs: [folder], note: L("\(pages.count) sayfa ayrıldı", "\(pages.count) pages split"))
    }

    nonisolated static func keepPages(_ input: URL, _ pages: [Int]) throws -> Made {
        let label = FileTools.pageLabel(pages)
        let output = FileTools.output(for: input, note: L("s. \(label)", "p. \(label)"))
        try PDFTools.keep(input, pages: pages, to: output)
        return Made(outputs: [output], note: L("\(pages.count) sayfa ayrıldı", "\(pages.count) pages extracted"))
    }

    nonisolated static func removePages(_ input: URL, _ pages: [Int]) throws -> Made {
        let output = FileTools.output(for: input, note: L("\(pages.count) sayfa silindi", "\(pages.count) pages removed"))
        try PDFTools.remove(input, pages: pages, to: output)
        return Made(outputs: [output], note: L("\(pages.count) sayfa silindi", "\(pages.count) pages removed"))
    }

    nonisolated static func reversePDF(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("ters sıra", "reversed"))
        try PDFTools.reverse(input, to: output)
        return Made(outputs: [output], note: L("Sıra ters çevrildi", "Order reversed"))
    }

    nonisolated static func rotatePDF(_ input: URL, by degrees: Int) throws -> Made {
        let output = FileTools.output(for: input, note: L("döndürülmüş", "rotated"))
        try PDFTools.rotate(input, by: degrees, to: output)
        return Made(outputs: [output], note: L("Döndürüldü", "Rotated"))
    }

    nonisolated static func saveText(_ input: URL) throws -> Made {
        let text = try PDFTools.text(input)
        let output = FileTools.output(for: input, note: nil, ext: "txt")
        do { try text.write(to: output, atomically: true, encoding: .utf8) } catch { throw FileToolError.cantWrite(output.lastPathComponent) }
        return Made(outputs: [output], note: L("\(text.count) karakter kaydedildi", "\(text.count) characters saved"))
    }

    nonisolated static func pdfImages(_ input: URL) throws -> Made {
        let name = input.deletingPathExtension().lastPathComponent
        let folder = FileTools.unique(L("\(name) görseller", "\(name) pictures"), nil, in: FileTools.folder(for: input))
        let pages = try PDFTools.images(input, into: folder, base: name)
        return Made(outputs: [folder], note: L("\(pages.count) sayfa PNG oldu", "\(pages.count) pages as PNG"))
    }

    nonisolated static func cleanPDF(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("temiz", "clean"))
        try PDFTools.stripMetadata(input, to: output)
        return Made(outputs: [output], note: L("Gizli bilgiler silindi", "Hidden details removed"))
    }

    /// Copies the text read from the files (a PDF's text layer, or the words in a picture).
    static func copyText(_ inputs: [URL], read: @escaping @Sendable (URL) throws -> String) {
        Monitor.panelActions.flash(L("Metin okunuyor…", "Reading the text…"))
        Task {
            let results = await Task.detached(priority: .userInitiated) { inputs.map { input in Result { try read(input) } } }.value
            let texts = results.compactMap { try? $0.get() }
            guard !texts.isEmpty else {
                let error = results.compactMap { result -> Error? in if case .failure(let error) = result { return error }; return nil }.first
                Monitor.panelActions.flash(error?.localizedDescription ?? L("Metin bulunamadı", "No text found"))
                return
            }
            let text = texts.joined(separator: "\n\n")
            ClipboardHistory.shared.writeOwn(text)
            Monitor.panelActions.flash(L("\(text.count) karakter kopyalandı", "\(text.count) characters copied"))
        }
    }

    /// Asks for a new password twice, then writes a locked copy of each PDF.
    static func protect(_ inputs: [URL]) {
        guard let password = askPassword(title: L("PDF'e şifre koy", "Add a password to the PDF"),
                                          message: L("Açarken bu şifre sorulacak. Unutursan geri alınamaz.",
                                                     "It will be asked for when opening. If you forget it, it can't be recovered."),
                                          confirm: true) else { return }
        run(inputs, label: L("Şifreleniyor", "Locking")) { input in
            let output = FileTools.output(for: input, note: L("şifreli", "locked"))
            try PDFTools.protect(input, password: password, to: output)
            return Made(outputs: [output], note: L("Şifre kondu", "Password added"))
        }
    }

    static func unlock(_ inputs: [URL]) {
        guard let password = askPassword(title: L("PDF'in şifresini kaldır", "Remove the PDF's password"),
                                          message: L("Şimdiki şifreyi yaz; şifresiz bir kopya kaydedilir.", "Type the current password; a copy without it is saved."),
                                          confirm: false) else { return }
        run(inputs, label: L("Şifre kaldırılıyor", "Unlocking")) { input in
            let output = FileTools.output(for: input, note: L("şifresiz", "unlocked"))
            try PDFTools.unlock(input, password: password, to: output)
            return Made(outputs: [output], note: L("Şifre kaldırıldı", "Password removed"))
        }
    }

    /// A password typed in a secure field (never in the launcher, whose text could be seen and remembered).
    private static func askPassword(title: String, message: String, confirm: Bool) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L("Tamam", "OK"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        let first = NSSecureTextField(frame: NSRect(x: 0, y: confirm ? 30 : 0, width: 260, height: 24))
        first.placeholderString = L("Şifre", "Password")
        let second = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        second.placeholderString = L("Şifre (tekrar)", "Password (again)")
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: confirm ? 54 : 24))
        box.addSubview(first)
        if confirm { box.addSubview(second) }
        alert.accessoryView = box
        alert.window.initialFirstResponder = first
        if confirm { first.nextKeyView = second }
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let password = first.stringValue
        guard !password.isEmpty else { return nil }
        if confirm, password != second.stringValue {
            Monitor.panelActions.flash(L("Şifreler aynı değil", "The passwords don't match"))
            return nil
        }
        return password
    }

    // MARK: Pictures

    nonisolated static func compressImage(_ input: URL) throws -> Made {
        let format = ImageTools.compressedFormat(for: input)
        let output = FileTools.output(for: input, note: L("küçük", "smaller"), ext: format.fileExtension)
        let sizes = try ImageTools.compress(input, output: output)
        return Made(outputs: [output], note: FileTools.saving(before: sizes.before, after: sizes.after))
    }

    nonisolated static func convert(_ input: URL, to format: ImageTools.Format) throws -> Made {
        if ImageTools.Format.of(input) == format { return Made(outputs: [], note: nil) }
        let output = FileTools.output(for: input, note: nil, ext: format.fileExtension)
        try ImageTools.convert(input, to: format, output: output)
        return Made(outputs: [output], note: L("\(format.title) oldu · \(FileTools.bytes(FileTools.size(output)))",
                                                "Now \(format.title) · \(FileTools.bytes(FileTools.size(output)))"))
    }

    nonisolated static func resize(_ input: URL, to size: ImageTools.Resize) throws -> Made {
        let output = FileTools.output(for: input, note: size.label)
        try ImageTools.resize(input, to: size, output: output)
        let info = ImageTools.info(output)
        return Made(outputs: [output], note: info.map { "\($0.width)×\($0.height) · \(FileTools.bytes(FileTools.size(output)))" })
    }

    nonisolated static func cleanImage(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("temiz", "clean"))
        try ImageTools.stripMetadata(input, output: output)
        return Made(outputs: [output], note: L("Konum ve kamera bilgisi silindi", "Location and camera details removed"))
    }

    nonisolated static func rotateImage(_ input: URL, by degrees: Int) throws -> Made {
        let output = FileTools.output(for: input, note: L("döndürülmüş", "rotated"))
        try ImageTools.rotate(input, by: degrees, output: output)
        return Made(outputs: [output], note: L("Döndürüldü", "Rotated"))
    }

    nonisolated static func removeBackground(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("arka plansız", "no background"), ext: "png")
        try ImageTools.removeBackground(input, output: output)
        return Made(outputs: [output], note: L("Arka plan kaldırıldı", "Background removed"))
    }

    nonisolated static func appIcon(_ input: URL) throws -> Made {
        let name = input.deletingPathExtension().lastPathComponent
        let folder = FileTools.unique(L("\(name) ikon", "\(name) icon"), nil, in: FileTools.folder(for: input))
        let files = try ImageTools.appIcon(input, into: folder)
        return Made(outputs: [folder], note: L("\(files.count) ikon dosyası hazır", "\(files.count) icon files ready"))
    }
}

/// Finder's right-click → Services → "Edit with Nabız" (Info.plist's NSServices), for PDFs and pictures.
final class FileServices: NSObject, Sendable {
    static let shared = FileServices()

    @objc func openFileTools(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        MainActor.assumeIsolated { LauncherModel.openFileTools(urls) }
    }
}
