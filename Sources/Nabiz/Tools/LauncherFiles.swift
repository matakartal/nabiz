// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// PDF, picture, video and file tools in the launcher. Files come from Finder (right-click → Services → "Edit with Nabız"), the
/// file shelf, a file row's ⌘K or files copied with ⌘C; their name sits in the field and the text picks a tool:
/// "merge", "smaller", a page list ("1-3, 5") or a size ("50%", "1200", "800x600").
extension LauncherModel {
    /// Opens the launcher on these files with their tools.
    static func openFileTools(_ urls: [URL]) {
        let selection = FileTools.Selection(urls)
        guard !selection.isEmpty else {
            Monitor.panelActions.flash(L("Bir dosya seç", "Choose a file"))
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
        let words = ["pdf", "gorsel", "gorseller", "image", "images", "resim", "foto", "photo", "video", "videolar", "videos",
                     "dosya araclari", "file tools", "checksum"]
        guard words.contains(word) else { return [] }
        let files = Self.filesAtHand
        let selection = FileTools.Selection(files)
        let item: LauncherItem
        if selection.isEmpty {
            item = LauncherItem(id: "files:how", icon: .symbol("doc.badge.gearshape"), title: L("PDF, görsel ve video araçları", "PDF, picture and video tools"),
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

    /// The tools for these files, the ones the text asks for first. No preview beside them: the list stays wide so
    /// each tool's one-line explanation shows.
    /// `query` is the text as typed: a rename's replacement keeps its spaces ("IMG_=>Holiday ").
    func fileToolSections(_ selection: FileTools.Selection, query: String) -> [LauncherSection] {
        if let rename = renameSections(selection, query: query) { return rename }
        var sections = toolSections(selection, query: query)
        if query.trimmingCharacters(in: .whitespaces).isEmpty, let undo = renameUndoFirst(selection) { sections.insert(undo, at: 0) }
        return sections
    }

    private func toolSections(_ selection: FileTools.Selection, query: String) -> [LauncherSection] {
        var sections: [LauncherSection] = []
        let query = query.trimmingCharacters(in: .whitespaces)

        // Page numbers typed: keep or remove them, for one PDF.
        if selection.pdfs.count == 1, let count = FileFacts.pdf(selection.pdfs[0])?.pages,
           let pages = FileTools.pages(query, count: count) {
            sections.append(LauncherSection(id: "ft-pages", title: L("Sayfalar", "Pages"), items: pageRows(selection.pdfs[0], pages: pages, count: count)))
        }
        // "watermark DRAFT": stamp it on the PDFs.
        let openPDFs = selection.pdfs.filter { FileFacts.pdf($0)?.locked == false }
        let images = selection.images
        if !openPDFs.isEmpty || !images.isEmpty, let words = Self.watermarkText(query) {
            var items: [LauncherItem] = []
            if !openPDFs.isEmpty {
                items.append(row("watermark", "drop.halffull", L("“\(words)” filigranını ekle", "Add “\(words)” as a watermark"),
                                 L("her sayfada çapraz, soluk", "across every page, faint")) { [weak self] in
                    self?.close()
                    FileJobs.run(openPDFs, label: L("Filigran ekleniyor", "Adding the watermark"), work: { try FileJobs.watermark($0, words) })
                })
            }
            if !images.isEmpty {
                items.append(row("img-watermark", "drop.halffull",
                                 openPDFs.isEmpty ? L("“\(words)” filigranını ekle", "Add “\(words)” as a watermark")
                                     : L("Görsellere “\(words)” filigranı", "“\(words)” on the pictures"),
                                 L("bütün görselde eğik ve tekrar tekrar, kesilip atılamaz", "slanted and repeated over the whole picture, can't be cropped off")) { [weak self] in
                    self?.close()
                    FileJobs.run(images, label: L("Filigran ekleniyor", "Adding the watermark"), work: { try FileJobs.watermarkImage($0, words) })
                })
            }
            sections.append(LauncherSection(id: "ft-mark", title: L("Filigran", "Watermark"), items: items))
        }
        // "every 5": split into parts of five pages.
        if !openPDFs.isEmpty, let every = Self.splitEvery(query) {
            let biggest = openPDFs.compactMap { FileFacts.pdf($0)?.pages }.max() ?? 0
            sections.append(LauncherSection(id: "ft-split", title: L("Böl", "Split"), items: [
                row("split-every", "rectangle.split.3x1", L("\(every) sayfada bir böl", "Split every \(every) pages"),
                    L("\(Int((Double(biggest) / Double(every)).rounded(.up))) parça, bir klasöre", "\(Int((Double(biggest) / Double(every)).rounded(.up))) parts, into a folder")) { [weak self] in
                    self?.close()
                    FileJobs.run(openPDFs, label: L("Bölünüyor", "Splitting"), work: { try FileJobs.split($0, every: every) })
                },
            ]))
        }
        // "500kb": a copy under that size.
        if !images.isEmpty, let limit = ImageTools.byteLimit(query) {
            let total = images.map(FileTools.size).reduce(0, +)
            sections.append(LauncherSection(id: "ft-fit", title: L("Dosya boyutu", "File size"), items: [
                row("img-fit", "arrow.down.to.line", L("\(FileTools.bytes(limit)) altına indir", "Get it under \(FileTools.bytes(limit))"),
                    images.count == 1 ? L("şimdi \(FileTools.bytes(total)) · önce kalite, gerekirse boyut düşer",
                                          "now \(FileTools.bytes(total)) · quality first, then the size if needed")
                        : L("her biri ayrı ayrı · \(images.count) görsel", "each one on its own · \(images.count) pictures")) { [weak self] in
                    self?.close()
                    FileJobs.run(images, label: L("Küçültülüyor", "Making them smaller"), work: { try FileJobs.fitImage($0, under: limit) })
                },
            ]))
        }
        let videos = selection.videos
        if !videos.isEmpty, let limit = ImageTools.byteLimit(query) {
            let total = videos.map(FileTools.size).reduce(0, +)
            let row = row("vid-fit", "arrow.down.to.line", L("Videoyu \(FileTools.bytes(limit)) altına indir", "Get the video under \(FileTools.bytes(limit))"),
                          videos.count == 1 ? L("şimdi \(FileTools.bytes(total)) · MP4, gerekirse görüntü küçülür",
                                                "now \(FileTools.bytes(total)) · MP4, the picture gets smaller if needed")
                              : L("her biri ayrı ayrı · \(videos.count) video", "each one on its own · \(videos.count) videos")) { [weak self] in
                self?.close()
                FileJobs.runAsync(videos, label: L("Video küçültülüyor", "Making the video smaller"), work: { try await FileJobs.fitVideo($0, under: limit, progress: $1) })
            }
            if let index = sections.firstIndex(where: { $0.id == "ft-fit" }) {
                sections[index].items.append(row)
            } else {
                sections.append(LauncherSection(id: "ft-fit", title: L("Dosya boyutu", "File size"), items: [row]))
            }
        }
        // "0:10-0:45", "kırp -0:30": keep that part of the videos.
        if !videos.isEmpty, let range = VideoTools.TrimRange.parse(query) {
            sections.append(LauncherSection(id: "ft-trim", title: L("Kırp", "Trim"), items: [trimRow(videos, range)]))
        }
        // A hash pasted: does the file match it?
        if let expected = FileHash.expected(query) {
            sections.append(LauncherSection(id: "ft-check", title: L("Doğrula", "Check"), items: [hashCheckRow(selection.all, expected, from: L("yazdığın", "the one typed"))]))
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
        if !selection.videos.isEmpty {
            let rows = matching(videoRows(selection.videos))
            if !rows.isEmpty { sections.append(LauncherSection(id: "ft-video", title: "Video", items: rows)) }
        }
        let fileRows = matching(fileRows(selection.all, query: query))
        if !fileRows.isEmpty { sections.append(LauncherSection(id: "ft-file", title: L("Dosya", "File"), items: fileRows)) }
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
        let pages = open.compactMap { FileFacts.pdf($0)?.pages }.reduce(0, +)

        rows.append((row("edit", "pencil.and.outline", L("PDF'i düzenle…", "Edit the PDF…"),
                         L("metni değiştir, yaz, vurgula, çiz, imzala, karart", "change the text, write, highlight, draw, sign, black out")) { [weak self] in
            self?.close()
            for url in open.filter({ !locked.contains($0) }).prefix(4) { PDFEditor.show(url) }
        }, "edit editor change text write sign signature draw highlight redact düzenle değiştir yaz imza çiz vurgula karart"))
        let unsigned = L("önce imzanı bir kez çiz", "draw your signature once first")
        rows.append((row("sign-send", "paperplane", L("İmzala ve gönder", "Sign and send"),
                         SignatureStore.isSaved ? L("imzan son sayfanın sağ altına, sonra yeni bir e-postaya", "your signature at the bottom right of the last page, then into a new e-mail")
                                                : unsigned) { [weak self] in
            self?.close()
            FileJobs.signAndSend(open)
        }, "sign send mail email signature imzala gönder e-posta posta imza"))
        rows.append((row("sign", "signature", L("İmzala", "Sign"),
                         SignatureStore.isSaved ? L("imzan son sayfanın sağ altına, yeni bir PDF olarak", "your signature at the bottom right of the last page, as a new PDF")
                                                : unsigned) { [weak self] in
            self?.close()
            FileJobs.sign(open)
        }, "sign signature imzala imza"))
        rows.append((row("organize", "square.grid.3x3", L("Sayfaları düzenle…", "Arrange the pages…"),
                         L("\(pages) sayfa: sürükle, döndür, sil, ayır", "\(pages) pages: drag, rotate, delete, pick")) { [weak self] in
            self?.close()
            PDFOrganizer.show(selection.all.filter { !locked.contains($0) })
        }, "organize arrange reorder pages thumbnails düzenle sırala sayfa sürükle"))
        if selection.all.count >= 2 {
            let mixed = !selection.images.isEmpty
            let inputs = selection.all.filter { !locked.contains($0) }
            rows.append((row("merge", "doc.on.doc", mixed ? L("Tek PDF'te birleştir", "Merge into one PDF") : L("PDF'leri birleştir", "Merge the PDFs"),
                             L("\(inputs.count) dosya, ad sırasıyla · her biri yer imiyle", "\(inputs.count) files, in name order · a bookmark each")) { [weak self] in
                self?.close()
                FileJobs.merge(inputs)
            }, "merge combine join birleştir tek"))
        }
        let total = facts.map(\.size).reduce(0, +)
        rows.append((row("pdf-compress", "arrow.down.right.and.arrow.up.left", L("Küçült", "Make smaller"),
                         L("görseller 150 dpi, baskıya da yeter · şimdi \(FileTools.bytes(total))",
                           "pictures at 150 dpi, still fine to print · now \(FileTools.bytes(total))")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Küçültülüyor", "Making it smaller"), work: { try FileJobs.compressPDF($0, strong: false) })
        }, "compress smaller shrink reduce küçült sıkıştır boyut"))
        rows.append((row("pdf-compress-strong", "arrow.down.right.and.arrow.up.left.circle", L("Çok küçült", "Make much smaller"),
                         L("e-posta ve yükleme sınırları için · ekranda net", "for e-mail and upload limits · sharp on screen")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Küçültülüyor", "Making it smaller"), work: { try FileJobs.compressPDF($0, strong: true) })
        }, "compress strong email mail smaller küçült sıkıştır e-posta"))

        if open.count == 1, let count = FileFacts.pdf(open[0])?.pages, count > 1 {
            rows.append((row("pages-hint", "number", L("Sayfa seç ya da çıkar", "Pick or remove pages"),
                             L("numaralarını yaz: 1-3, 5 · son", "type the numbers: 1-3, 5 · last")) {
                Monitor.panelActions.flash(L("Sayfa numaralarını yaz, örneğin 1-3, 5", "Type the page numbers, like 1-3, 5"))
            }, "pages extract delete remove sayfa seç sil çıkar"))
            rows.append((row("split", "rectangle.split.3x1", L("Her sayfayı ayrı PDF yap", "Split into single pages"),
                             L("\(count) sayfa, bir klasöre · \"her 5\" yazarsan beşer beşer", "\(count) pages, into a folder · type \"every 5\" for fives")) { [weak self] in
                self?.close()
                FileJobs.run(open, label: L("Bölünüyor", "Splitting"), work: { try FileJobs.split($0, every: 1) })
            }, "split pages böl ayır sayfa her every"))
            rows.append((row("reverse", "arrow.up.arrow.down", L("Sayfa sırasını ters çevir", "Reverse the page order"), names) { [weak self] in
                self?.close()
                FileJobs.run(open, label: L("Çevriliyor", "Reversing"), work: FileJobs.reversePDF)
            }, "reverse order ters sıra"))
        }
        rows.append((row("pdf-right", "rotate.right", L("Sağa döndür", "Rotate right"), L("bütün sayfalar · tek sayfa için: Sayfaları düzenle", "every page · for one page: Arrange the pages")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotatePDF($0, by: 90) })
        }, "rotate turn döndür çevir"))
        rows.append((row("pdf-left", "rotate.left", L("Sola döndür", "Rotate left"), L("bütün sayfalar", "every page")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Döndürülüyor", "Rotating"), work: { try FileJobs.rotatePDF($0, by: 270) })
        }, "rotate turn döndür çevir"))

        let scanned = open.contains { (FileFacts.pdf($0)?.scanned ?? 0) > 0 }
        var text = row("text", "text.quote", L("Metnini kopyala", "Copy its text"),
                       scanned ? L("taranmış sayfalar da okunur · ⌘↩ dosyaya kaydeder", "scanned pages are read too · ⌘↩ saves a file")
                               : L("⌘↩ metin dosyası olarak kaydeder", "⌘↩ saves it as a text file")) { [weak self] in
            self?.close()
            FileJobs.copyText(open, read: { try PDFTools.text($0) })
        }
        text.secondaryTitle = L("Kaydet", "Save")
        text.secondary = { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Metin çıkarılıyor", "Reading the text"), work: FileJobs.saveText)
        }
        rows.append((text, "text copy metin kopyala ocr txt"))
        if scanned {
            rows.append((row("ocr", "text.viewfinder", L("Aranabilir yap", "Make it searchable"),
                             L("taranmış sayfalardaki yazı seçilir, aranır, kopyalanır", "text on scanned pages can be searched, selected and copied")) { [weak self] in
                self?.close()
                FileJobs.run(open, label: L("Yazılar okunuyor", "Reading the pages"), work: FileJobs.makeSearchable)
            }, "ocr searchable scan aranabilir tara metin tanı"))
        }
        rows.append((row("numbers", "number.square", L("Sayfa numarası ekle", "Add page numbers"), L("altta ortada: 1 / \(max(1, pages))", "bottom middle: 1 / \(max(1, pages))")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Numaralanıyor", "Numbering"), work: FileJobs.pageNumbers)
        }, "page numbers numara sayfa numarası"))
        rows.append((row("watermark-hint", "drop.halffull", L("Filigran ekle", "Add a watermark"),
                         L("yaz: filigran GİZLİ", "type: watermark DRAFT")) {
            Monitor.panelActions.flash(L("Yaz: filigran ve yazısı, örneğin filigran TASLAK", "Type watermark and its words, like watermark DRAFT"))
        }, "watermark stamp filigran damga taslak gizli"))
        if open.contains(where: { FileFacts.pdf($0)?.hasAnnotations == true }) {
            rows.append((row("flatten", "square.3.layers.3d.down.right", L("Formu ve notları sabitle", "Flatten forms and notes"),
                             L("doldurulan alanlar sayfanın parçası olur", "filled-in fields become part of the page")) { [weak self] in
                self?.close()
                FileJobs.run(open, label: L("Sabitleniyor", "Flattening"), work: FileJobs.flatten)
            }, "flatten form annotations sabitle düzleştir form not"))
        }
        rows.append((row("pdf-png", "photo.on.rectangle", L("Sayfaları PNG yap", "Pages to PNG"),
                         L("her sayfa bir görsel, bir klasöre", "each page a picture, into a folder")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Görsele çevriliyor", "Making pictures"), work: FileJobs.pdfImages)
        }, "png image jpg görsel resim"))
        rows.append((row("protect", "lock", L("Şifre koy…", "Add a password…"), L("açmak için şifre sorar", "asks for it to open")) { [weak self] in
            self?.close()
            FileJobs.protect(open)
        }, "password lock protect encrypt şifre kilit"))
        let limited = open.filter { FileFacts.pdf($0)?.restricted == true }
        if !limited.isEmpty {
            rows.append((row("unrestrict", "lock.open", L("Kısıtlamaları kaldır", "Remove the restrictions"),
                             L("yazdırma ve kopyalama yasağı kalkar", "printing and copying are allowed again")) { [weak self] in
                self?.close()
                FileJobs.run(limited, label: L("Kısıtlamalar kaldırılıyor", "Removing the restrictions"), work: { try FileJobs.unlockFile($0, password: "") })
            }, "restrictions permissions unlock kısıtlama izin yazdır kopyala"))
        }
        let details = open.count == 1 ? FileFacts.metadata(open[0]) : []
        rows.append((row("pdf-clean", "eye.slash", L("Gizli bilgileri sil", "Remove hidden details"),
                         details.isEmpty ? L("başlık, yazar, hazırlayan uygulama", "title, author, the app that made it")
                                         : details.prefix(3).joined(separator: " · ")) { [weak self] in
            self?.close()
            FileJobs.run(open, label: L("Temizleniyor", "Cleaning"), work: FileJobs.cleanPDF)
        }, "metadata author clean privacy gizli bilgi yazar temizle"))
        return rows
    }

    /// "watermark DRAFT", "filigran GİZLİ": the words, as typed.
    nonisolated static func watermarkText(_ query: String) -> String? {
        let words = query.split(separator: " ", maxSplits: 1).map(String.init)
        guard words.count == 2, ["filigran", "watermark", "damga", "stamp"].contains(Fuzzy.fold(words[0])) else { return nil }
        let text = words[1].trimmingCharacters(in: .whitespaces)
        return text.isEmpty || text.count > 60 ? nil : text
    }

    /// "her 5", "every 5", "5'er", "5 sayfada bir": pages per part.
    nonisolated static func splitEvery(_ query: String) -> Int? {
        let folded = Fuzzy.fold(query.trimmingCharacters(in: .whitespaces))
        let patterns = [/^(?:her|every|split|bol)\s+(\d+)(?:\s+sayfa(?:da)?(?:\s+bir)?)?$/, /^(\d+)\s*'?(?:er|ar|ser|sar)$/, /^(\d+)\s+sayfada\s+bir$/]
        for pattern in patterns {
            if let match = folded.firstMatch(of: pattern), let value = Int(match.1), value >= 1 { return value }
        }
        return nil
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
        rows.append((row("img-edit", "pencil.and.outline", images.count == 1 ? L("Düzenle…", "Edit…") : L("Düzenleyicide aç…", "Open in the editor…"),
                         L("kırp, ok ve yazı ekle, karart, bulanıklaştır", "crop, add arrows and text, black out, blur")) { [weak self] in
            self?.close()
            for url in images.prefix(4) { ShotEditor.show(file: url) }
        }, "edit editor crop annotate arrow text blur redact düzenle kırp ok yazı işaretle bulanıklaştır karart"))
        rows.append((row("img-compress", "arrow.down.right.and.arrow.up.left", L("Küçült", "Make smaller"),
                         L("ekran görüntüleri net kalır · konum ve kamera bilgisi silinir · \(FileTools.bytes(total))",
                           "screenshots stay sharp · location and camera details removed · \(FileTools.bytes(total))")) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Küçültülüyor", "Making them smaller"), work: FileJobs.compressImage)
        }, "compress smaller shrink optimize küçült sıkıştır"))
        if images.count > 1 {
            rows.append((row("img-stack", "rectangle.split.1x2", L("Alt alta birleştir", "Join one under the other"),
                             L("\(images.count) görsel, ad sırasıyla, tek resim", "\(images.count) pictures, in name order, one picture")) { [weak self] in
                self?.close()
                FileJobs.join(images, .stacked)
            }, "combine join stack vertical merge birleştir alt alta uzun"))
            rows.append((row("img-side", "rectangle.split.2x1", L("Yan yana birleştir", "Join side by side"),
                             L("\(images.count) görsel, ad sırasıyla, tek resim", "\(images.count) pictures, in name order, one picture")) { [weak self] in
                self?.close()
                FileJobs.join(images, .sideBySide)
            }, "combine join horizontal merge birleştir yan yana"))
        }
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
                         L("yaz: %30, 800, 1200x800 ya da 500kb · şimdi \(sizeNote)", "type: 30%, 800, 1200x800 or 500kb · now \(sizeNote)")) {
            Monitor.panelActions.flash(L("Boyutu yaz: %30, 800, 1200x800 ya da 500kb", "Type the size: 30%, 800, 1200x800 or 500kb"))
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

        rows.append((row("faces", "face.dashed", L("Yüzleri gizle", "Hide the faces"),
                         L("kare kare, geri açılamaz · bu Mac'te", "in blocks that can't be undone · on this Mac")) { [weak self] in
            self?.close()
            FileJobs.run(images, label: L("Yüzler gizleniyor", "Hiding the faces"), work: FileJobs.hideFaces)
        }, "faces blur pixelate privacy anonymize yüz gizle bulanıklaştır pikselleştir mahremiyet"))
        rows.append((row("img-mark-hint", "drop.halffull", L("Filigran ekle", "Add a watermark"),
                         L("yaz: filigran ve metni, örneğin “filigran TASLAK”", "type: watermark and the words, e.g. “watermark DRAFT”")) {
            Monitor.panelActions.flash(L("Yaz: filigran TASLAK", "Type: watermark DRAFT"))
        }, "watermark stamp filigran damga"))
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
        rows.append((row("qr", "qrcode.viewfinder", L("QR kodunu oku", "Read the QR code"),
                         L("içindekini kopyalar · 2FA kurulumuysa kodu verir", "copies what it holds · gives the code for a 2FA setup")) { [weak self] in
            self?.close()
            FileJobs.readCodes(images[0])
        }, "qr barcode code scan 2fa otp barkod tara kod oku"))
        if images.count == 1 {
            rows.append((row("colors", "paintpalette", L("Renklerini kopyala", "Copy its colours"),
                             L("en çok kullanılan 6 renk, hex olarak", "the 6 most used colours, as hex")) { [weak self] in
                self?.close()
                FileJobs.copyColors(images[0])
            }, "colors colours palette hex renk palet"))
            rows.append((row("icon", "app.badge", L("Uygulama ikonu yap", "Make an app icon"),
                             L(".icns, favicon ve 1024 px PNG", ".icns, favicon and a 1024 px PNG")) { [weak self] in
                self?.close()
                FileJobs.run(images, label: L("İkon hazırlanıyor", "Making the icon"), work: FileJobs.appIcon)
            }, "icon icns favicon ikon uygulama app"))
        }
        if images.count == 1, let toPDF { rows.append(toPDF) }
        return rows
    }

    private func videoRows(_ videos: [URL]) -> [(LauncherItem, String)] {
        let total = videos.map(FileTools.size).reduce(0, +)
        let names = count(videos, one: "", many: { L("\($0) video", "\($0) videos") })
        var rows: [(LauncherItem, String)] = []
        rows.append((row("vid-compress", "arrow.down.right.and.arrow.up.left", L("Küçült", "Make smaller"),
                         L("MP4, her yerde açılır · en çok 1080p · \(FileTools.bytes(total))",
                           "MP4, opens everywhere · 1080p at most · \(FileTools.bytes(total))")) { [weak self] in
            self?.close()
            FileJobs.runAsync(videos, label: L("Video küçültülüyor", "Making the video smaller"), work: FileJobs.compressVideo)
        }, "compress smaller shrink mp4 küçült sıkıştır"))
        rows.append((row("vid-size-hint", "arrow.down.to.line", L("Belli bir boyutun altına indir", "Get it under a size"),
                         L("yaz: 25mb, 10mb · e-posta, Discord, WhatsApp için", "type: 25mb, 10mb · for e-mail, Discord, WhatsApp")) {
            Monitor.panelActions.flash(L("Boyutu yaz: 25mb", "Type the size: 25mb"))
        }, "size limit mb boyut sınır discord whatsapp mail"))
        rows.append((row("vid-trim-hint", "scissors", L("Kırp", "Trim"),
                         L("yaz: 0:10-0:45 · ilk 30 saniye için -0:30, 1:00'dan sonrası için 1:00-",
                           "type: 0:10-0:45 · -0:30 for the first 30 seconds, 1:00- for the rest from 1:00")) {
            Monitor.panelActions.flash(L("Tutulacak kısmı yaz: 0:10-0:45", "Type the part to keep: 0:10-0:45"))
        }, "trim cut shorten clip kırp kes kısalt parça"))
        rows.append((row("vid-gif", "photo.stack", L("GIF yap", "Make a GIF"),
                         L("döngülü, en çok ilk 30 saniye", "looping, the first 30 seconds at most")) { [weak self] in
            self?.close()
            FileJobs.runAsync(videos, label: L("GIF yapılıyor", "Making the GIF"), work: FileJobs.videoGIF)
        }, "gif animation animasyon hareketli"))
        rows.append((row("vid-audio", "waveform", L("Sesini ayır", "Save its sound"), L("M4A olarak · \(names)", "as M4A · \(names)")) { [weak self] in
            self?.close()
            FileJobs.runAsync(videos, label: L("Ses ayrılıyor", "Saving the sound"), work: FileJobs.videoAudio)
        }, "audio sound extract m4a mp3 music ses müzik ayır çıkar"))
        rows.append((row("vid-mute", "speaker.slash", L("Sesini kaldır", "Remove its sound"),
                         L("görüntü olduğu gibi kalır", "the picture stays as it is")) { [weak self] in
            self?.close()
            FileJobs.runAsync(videos, label: L("Ses kaldırılıyor", "Removing the sound"), work: FileJobs.muteVideo)
        }, "mute silent remove audio sessiz sesi kaldır sil"))
        return rows
    }

    /// "Trim: 0:10 – 0:45". An end before the start shows why here instead of running.
    private func trimRow(_ videos: [URL], _ range: VideoTools.TrimRange) -> LauncherItem {
        let title = L("Kırp: \(range.label)", "Trim: \(range.label)")
        guard !range.isEmpty else {
            return row("vid-trim", "scissors", title, L("başlangıç bitişten önce olmalı", "the start has to come before the end")) {
                Monitor.panelActions.flash(FileToolError.trimEmpty.localizedDescription)
            }
        }
        let subtitle = videos.count == 1 ? L("bu kısım yeni bir dosyaya, kalite düşmez", "this part into a new file, no quality lost")
            : L("her biri ayrı ayrı · \(videos.count) video", "each one on its own · \(videos.count) videos")
        return row("vid-trim", "scissors", title, subtitle) { [weak self] in
            self?.close()
            FileJobs.runAsync(videos, label: L("Video kırpılıyor", "Trimming the video"), work: { try await FileJobs.trimVideo($0, range, progress: $1) })
        }
    }

    /// Every file: its fingerprint, to check a download against the one its site shows.
    private func fileRows(_ files: [URL], query: String) -> [(LauncherItem, String)] {
        var rows: [(LauncherItem, String)] = []
        // A hash copied from a website: offer the check first.
        if let copied = NSPasteboard.general.string(forType: .string), copied.count < 300, let expected = FileHash.expected(copied) {
            rows.append((hashCheckRow(files, expected, from: L("panodaki", "the copied one")), "hash check verify checksum doğrula karşılaştır"))
        }
        rows.append((row("sha256", "number", L("SHA-256'yı kopyala", "Copy the SHA-256"),
                         files.count == 1 ? L("dosyanın parmak izi · indirilen dosyayı doğrulamak için hash'i yapıştır",
                                              "the file's fingerprint · paste a hash to check a download")
                             : L("\(files.count) dosya, her biri bir satır", "\(files.count) files, one line each")) { [weak self] in
            self?.close()
            FileJobs.copyHash(files, .sha256)
        }, "hash checksum sha256 sha-256 fingerprint verify parmak izi doğrula"))
        rows.append((renameHelpRow(), "rename adlandır isim ad değiştir numara tarih date number büyük küçük harf upper lower title"))
        // The older kinds only when asked for by name.
        if !query.isEmpty {
            for kind in [DevUtils.HashKind.md5, .sha1, .sha512] {
                let name = kind == .md5 ? "MD5" : kind == .sha1 ? "SHA-1" : "SHA-512"
                rows.append((row("hash-\(kind.rawValue)", "number", L("\(name) kopyala", "Copy the \(name)"), nil) { [weak self] in
                    self?.close()
                    FileJobs.copyHash(files, kind)
                }, "hash checksum \(kind.rawValue) \(name)"))
            }
        }
        return rows
    }

    private func hashCheckRow(_ files: [URL], _ expected: (kind: DevUtils.HashKind, hex: String), from: String) -> LauncherItem {
        let name = expected.kind.rawValue.uppercased().replacingOccurrences(of: "SHA", with: "SHA-")
        return row("hash-check", "checkmark.shield", L("\(from.prefix(1).uppercased() + from.dropFirst()) \(name) ile karşılaştır",
                                                       "Check against \(from) \(name)"),
                   "\(expected.hex.prefix(12))…\(expected.hex.suffix(6)) · " + (files.count == 1 ? files[0].lastPathComponent : L("\(files.count) dosya", "\(files.count) files"))) { [weak self] in
            self?.close()
            FileJobs.checkHash(files, expected)
        }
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
        let title = url.pathExtension.lowercased() == "pdf" ? L("PDF araçları…", "PDF tools…")
            : ImageTools.isImage(url) ? L("Görsel araçları…", "Picture tools…")
            : VideoTools.isVideo(url) ? L("Video araçları…", "Video tools…") : L("Dosya araçları…", "File tools…")
        return LauncherAction(id: "fileTools", title: title,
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
        /// Opens without a password but forbids printing or copying.
        var restricted = false
        /// Pages with no text of their own, among the first ones looked at.
        var scanned = 0
        /// Notes, links or form fields.
        var hasAnnotations = false
    }

    private static var pdfs: [String: (Date, PDF)] = [:]
    private static var images: [String: (Date, ImageTools.Info)] = [:]
    private static var details: [String: (Date, [String])] = [:]

    private static func modified(_ url: URL) -> Date {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
    }

    static func pdf(_ url: URL) -> PDF? {
        let date = modified(url)
        if let kept = pdfs[url.path], kept.0 == date { return kept.1 }
        guard let document = try? PDFTools.open(url) else { return nil }
        var facts = PDF(pages: document.pageCount, locked: document.isLocked, size: FileTools.size(url))
        if !document.isLocked {
            facts.restricted = document.isEncrypted && (!document.allowsCopying || !document.allowsPrinting)
            // Enough to tell a scan from a text PDF without reading a whole book while typing.
            for index in 0..<min(document.pageCount, 12) {
                if let page = document.page(at: index) {
                    if !page.annotations.filter({ $0.type != "Link" }).isEmpty { facts.hasAnnotations = true }
                    if (page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").count < 3 { facts.scanned += 1 }
                }
            }
        }
        pdfs[url.path] = (date, facts)
        return facts
    }

    /// A PDF's title, author and the app that made it, read once per file version, not again on every key.
    static func metadata(_ url: URL) -> [String] {
        let date = modified(url)
        if let kept = details[url.path], kept.0 == date { return kept.1 }
        let found = PDFTools.metadata(url)
        details[url.path] = (date, found)
        return found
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
                inputs.enumerated().map { number, input in
                    // Several files: how far along, in the menu bar.
                    if inputs.count > 1 {
                        Task { @MainActor in Monitor.panelActions.flash("\(label)… \(number + 1)/\(inputs.count)") }
                    }
                    return Result { try work(input) }
                }
            }.value
            finish(results, started: started, label: label)
        }
    }

    /// Jobs still running, so a late progress line doesn't cover the result.
    private static var running = Set<UUID>()

    /// For slow work that reports how far it got (videos): "Making the video smaller… 42%" in the menu bar.
    static func runAsync(_ inputs: [URL], label: String,
                         work: @escaping @Sendable (URL, @escaping @Sendable (Double) -> Void) async throws -> Made) {
        Monitor.panelActions.flash(label + "…")
        let started = Date()
        let job = UUID()
        running.insert(job)
        Task {
            var results: [Result<Made, Error>] = []
            for (number, input) in inputs.enumerated() {
                let title = inputs.count > 1 ? "\(label) \(number + 1)/\(inputs.count)" : label
                let result = await Task.detached(priority: .userInitiated) { () -> Result<Made, Error> in
                    do {
                        return .success(try await work(input) { fraction in
                            let percent = Int(fraction * 100)
                            Task { @MainActor in
                                guard running.contains(job) else { return }
                                Monitor.panelActions.flash(L("\(title)… %\(percent)", "\(title)… \(percent)%"))
                            }
                        })
                    } catch {
                        return .failure(error)
                    }
                }.value
                results.append(result)
            }
            running.remove(job)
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

    nonisolated static func compressPDF(_ input: URL, strong: Bool) throws -> Made {
        let output = FileTools.output(for: input, note: strong ? L("çok küçük", "much smaller") : L("küçük", "smaller"))
        let sizes = try PDFTools.compress(input, to: output, strong: strong)
        return Made(outputs: [output], note: FileTools.saving(before: sizes.before, after: sizes.after))
    }

    nonisolated static func split(_ input: URL, every: Int = 1) throws -> Made {
        let name = input.deletingPathExtension().lastPathComponent
        let folder = FileTools.unique(every == 1 ? L("\(name) sayfalar", "\(name) pages") : L("\(name) parçalar", "\(name) parts"), nil,
                                      in: FileTools.folder(for: input))
        if every == 1 {
            let pages = try PDFTools.split(input, into: folder, base: name)
            return Made(outputs: [folder], note: L("\(pages.count) sayfa ayrıldı", "\(pages.count) pages split"))
        }
        let parts = try PDFTools.split(input, into: folder, base: name, every: every)
        return Made(outputs: [folder], note: L("\(parts.count) parça", "\(parts.count) parts"))
    }

    nonisolated static func makeSearchable(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("aranabilir", "searchable"))
        let pages = try PDFTools.makeSearchable(input, to: output) { done, total in
            Task { @MainActor in Monitor.panelActions.flash(L("Yazılar okunuyor… \(done)/\(total)", "Reading the pages… \(done)/\(total)")) }
        }
        return Made(outputs: [output], note: L("\(pages) sayfa artık aranabilir", "\(pages) pages can now be searched"))
    }

    nonisolated static func pageNumbers(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("numaralı", "numbered"))
        try PDFTools.addPageNumbers(input, to: output)
        return Made(outputs: [output], note: L("Sayfa numaraları eklendi", "Page numbers added"))
    }

    nonisolated static func watermark(_ input: URL, _ words: String) throws -> Made {
        let output = FileTools.output(for: input, note: words)
        try PDFTools.addWatermark(input, text: words, to: output)
        return Made(outputs: [output], note: L("Filigran eklendi", "Watermark added"))
    }

    nonisolated static func flatten(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("sabit", "flattened"))
        try PDFTools.flatten(input, to: output)
        return Made(outputs: [output], note: L("Form ve notlar sabitlendi", "Forms and notes flattened"))
    }

    nonisolated static func unlockFile(_ input: URL, password: String) throws -> Made {
        let output = FileTools.output(for: input, note: L("şifresiz", "unlocked"))
        try PDFTools.unlock(input, password: password, to: output)
        return Made(outputs: [output], note: L("Şifre ve kısıtlamalar kaldırıldı", "Password and restrictions removed"))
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
        run(inputs, label: L("Şifre kaldırılıyor", "Unlocking")) { input in try unlockFile(input, password: password) }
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
        let made = try ImageTools.compress(input) { FileTools.output(for: input, note: L("küçük", "smaller"), ext: $0.fileExtension) }
        return Made(outputs: [made.url], note: FileTools.saving(before: made.before, after: made.after))
    }

    nonisolated static func fitImage(_ input: URL, under limit: Int64) throws -> Made {
        let made = try ImageTools.fit(input, under: limit) { FileTools.output(for: input, note: FileTools.bytes(limit), ext: $0.fileExtension) }
        let info = ImageTools.info(made.url)
        return Made(outputs: [made.url], note: FileTools.saving(before: made.before, after: made.after)
            + (info.map { " · \($0.width)×\($0.height)" } ?? ""))
    }

    nonisolated static func hideFaces(_ input: URL) throws -> Made {
        let output = FileTools.output(for: input, note: L("yüzler gizli", "faces hidden"), ext: ImageTools.ownFormat(input).fileExtension)
        let count = try ImageTools.hideFaces(input, output: output)
        return Made(outputs: [output], note: L("\(count) yüz gizlendi", count == 1 ? "1 face hidden" : "\(count) faces hidden"))
    }

    nonisolated static func watermarkImage(_ input: URL, _ words: String) throws -> Made {
        let output = FileTools.output(for: input, note: words, ext: ImageTools.ownFormat(input).fileExtension)
        try ImageTools.watermark(input, text: words, output: output)
        return Made(outputs: [output], note: L("Filigran eklendi", "Watermark added"))
    }

    /// What the QR code holds, copied; for a 2FA setup link, the code for now instead (the key isn't kept).
    static func readCodes(_ input: URL) {
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try ImageTools.readCodes(input) } }.value
            switch result {
            case .success(let codes):
                guard let first = codes.first else {
                    Monitor.panelActions.flash(FileToolError.noCodes.localizedDescription)
                    return
                }
                if let otp = TOTP.parse(first), first.lowercased().hasPrefix("otpauth://") {
                    let code = otp.code()
                    ClipboardHistory.shared.writeOwn(code)
                    let who = otp.issuer ?? otp.account ?? "2FA"
                    Monitor.panelActions.flash(L("\(who) kodu kopyalandı: \(TOTP.spaced(code)) · \(otp.secondsLeft()) sn",
                                                 "\(who) code copied: \(TOTP.spaced(code)) · \(otp.secondsLeft()) s"))
                } else {
                    ClipboardHistory.shared.writeOwn(codes.joined(separator: "\n"))
                    let shown = first.count > 60 ? String(first.prefix(60)) + "…" : first
                    Monitor.panelActions.flash(L("Kopyalandı: \(shown)", "Copied: \(shown)"))
                }
            case .failure(let error):
                Monitor.panelActions.flash(error.localizedDescription)
            }
        }
    }

    /// The pictures joined into one, next to the first.
    static func join(_ inputs: [URL], _ layout: ImageTools.Layout) {
        guard let first = inputs.first else { return }
        Monitor.panelActions.flash(L("Birleştiriliyor…", "Joining…"))
        let started = Date()
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Made, Error> in
                Result {
                    let url = try ImageTools.join(inputs, layout) { FileTools.output(for: first, note: L("birleşik", "joined"), ext: $0.fileExtension) }
                    let info = ImageTools.info(url)
                    return Made(outputs: [url], note: L("\(inputs.count) görsel birleşti", "\(inputs.count) pictures joined")
                        + (info.map { " · \($0.width)×\($0.height)" } ?? ""))
                }
            }.value
            finish([result], started: started, label: L("Birleştir", "Join"))
        }
    }

    // MARK: Videos

    nonisolated static func compressVideo(_ input: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let output = FileTools.output(for: input, note: L("küçük", "smaller"), ext: "mp4")
        let made = try await VideoTools.compress(input, output: output, progress: progress)
        return Made(outputs: [output], note: FileTools.saving(before: made.before, after: made.after))
    }

    nonisolated static func fitVideo(_ input: URL, under limit: Int64, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let output = FileTools.output(for: input, note: FileTools.bytes(limit), ext: "mp4")
        let made = try await VideoTools.fit(input, under: limit, output: output, progress: progress)
        return Made(outputs: [output], note: FileTools.saving(before: made.before, after: made.after))
    }

    nonisolated static func trimVideo(_ input: URL, _ range: VideoTools.TrimRange, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let (start, end) = try range.bounds(duration: try await VideoTools.info(input).seconds)
        let output = FileTools.output(for: input, note: VideoTools.TrimRange.fileNote(start: start, end: end), ext: VideoTools.trimmedExtension(for: input))
        try await VideoTools.trim(input, from: start, to: end, output: output, progress: progress)
        let part = "\(VideoTools.TrimRange.clock(start))–\(VideoTools.TrimRange.clock(end))"
        return Made(outputs: [output], note: L("Kırpıldı · \(part) · \(FileTools.bytes(FileTools.size(output)))",
                                                "Trimmed · \(part) · \(FileTools.bytes(FileTools.size(output)))"))
    }

    nonisolated static func videoGIF(_ input: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let output = FileTools.output(for: input, note: nil, ext: "gif")
        let made = try await VideoTools.gif(input, output: output, progress: progress)
        let seconds = Int(made.seconds.rounded())
        return Made(outputs: [output], note: L("GIF hazır · \(seconds) sn · \(FileTools.bytes(FileTools.size(output)))",
                                                "GIF ready · \(seconds) s · \(FileTools.bytes(FileTools.size(output)))")
            + (made.cut ? L(" · ilk 30 saniye", " · the first 30 seconds") : ""))
    }

    nonisolated static func videoAudio(_ input: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let output = FileTools.output(for: input, note: nil, ext: "m4a")
        try await VideoTools.extractAudio(input, output: output)
        return Made(outputs: [output], note: L("Ses ayrıldı · \(FileTools.bytes(FileTools.size(output)))", "Sound saved · \(FileTools.bytes(FileTools.size(output)))"))
    }

    nonisolated static func muteVideo(_ input: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> Made {
        let ext = ["mp4", "m4v"].contains(input.pathExtension.lowercased()) ? "mp4" : "mov"
        let output = FileTools.output(for: input, note: L("sessiz", "no sound"), ext: ext)
        try await VideoTools.removeAudio(input, output: output)
        return Made(outputs: [output], note: L("Ses kaldırıldı", "Sound removed"))
    }

    // MARK: Fingerprints

    /// One file's hash, or "hash  name" lines for several, copied.
    static func copyHash(_ inputs: [URL], _ kind: DevUtils.HashKind) {
        let name = kind == .md5 ? "MD5" : kind == .sha1 ? "SHA-1" : kind == .sha256 ? "SHA-256" : "SHA-512"
        Monitor.panelActions.flash(L("\(name) hesaplanıyor…", "Working out the \(name)…"))
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try inputs.map { (name: $0.lastPathComponent, hash: try FileHash.of($0, kind)) } }
            }.value
            switch result {
            case .success(let hashes):
                ClipboardHistory.shared.writeOwn(hashes.count == 1 ? hashes[0].hash : FileHash.listing(hashes))
                Monitor.panelActions.flash(hashes.count == 1 ? L("\(name) kopyalandı: \(hashes[0].hash.prefix(16))…", "\(name) copied: \(hashes[0].hash.prefix(16))…")
                                                             : L("\(hashes.count) dosyanın \(name)'sı kopyalandı", "\(name) of \(hashes.count) files copied"))
            case .failure(let error):
                Monitor.panelActions.flash(error.localizedDescription)
            }
        }
    }

    /// Says whether a file's hash is the expected one; with several files, which one is.
    static func checkHash(_ inputs: [URL], _ expected: (kind: DevUtils.HashKind, hex: String)) {
        Monitor.panelActions.flash(L("Karşılaştırılıyor…", "Checking…"))
        let started = Date()
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try inputs.first { try FileHash.of($0, expected.kind) == expected.hex } }
            }.value
            let message: String
            switch result {
            case .success(let match?):
                message = inputs.count == 1 ? L("Eşleşiyor: dosya sağlam", "It matches: the file is intact")
                    : L("\(match.lastPathComponent) eşleşiyor", "\(match.lastPathComponent) matches")
            case .success(nil):
                message = inputs.count == 1 ? L("Eşleşmiyor! Dosya farklı ya da bozuk", "It doesn't match! The file is different or damaged")
                    : L("Hiçbiri eşleşmiyor", "None of them match")
            case .failure(let error):
                message = error.localizedDescription
            }
            Monitor.panelActions.flash(message)
            if Date().timeIntervalSince(started) > 5 {
                Notifier.shared.post(id: "filetools-\(UUID().uuidString)", title: L("Hash karşılaştırma", "Hash check"), body: message, sound: false)
            }
        }
    }

    /// The picture's main colours, copied as hex codes on one line.
    static func copyColors(_ input: URL) {
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try ImageTools.mainColors(input) } }.value
            switch result {
            case .success(let colors):
                ClipboardHistory.shared.writeOwn(colors.joined(separator: " "))
                Monitor.panelActions.flash(L("\(colors.count) renk kopyalandı: \(colors.prefix(3).joined(separator: " "))…",
                                             "\(colors.count) colours copied: \(colors.prefix(3).joined(separator: " "))…"))
            case .failure(let error):
                Monitor.panelActions.flash(error.localizedDescription)
            }
        }
    }

    nonisolated static func convert(_ input: URL, to format: ImageTools.Format) throws -> Made {
        if ImageTools.Format.of(input) == format { return Made(outputs: [], note: nil) }
        let output = FileTools.output(for: input, note: nil, ext: format.fileExtension)
        try ImageTools.convert(input, to: format, output: output)
        return Made(outputs: [output], note: L("\(format.title) oldu · \(FileTools.bytes(FileTools.size(output)))",
                                                "Now \(format.title) · \(FileTools.bytes(FileTools.size(output)))"))
    }

    nonisolated static func resize(_ input: URL, to size: ImageTools.Resize) throws -> Made {
        let output = FileTools.output(for: input, note: size.label, ext: ImageTools.ownExtension(input))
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
        let output = FileTools.output(for: input, note: L("döndürülmüş", "rotated"), ext: ImageTools.ownExtension(input))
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
