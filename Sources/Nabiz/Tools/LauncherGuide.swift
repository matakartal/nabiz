// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// What kind of thing a command is: the heading it sits under when ">" lists every command, and the short note on
/// the right of its row when it has no shortcut to show there.
enum CommandGroup: Int, CaseIterable, Comparable {
    case nabiz, ai, time, capture, sound, windows, system, dev, scripts, tools

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// The heading in the ">" list.
    var title: String {
        switch self {
        case .nabiz: "Nabız"
        case .ai: "AI"
        case .time: L("Zaman ve odak", "Time and focus")
        case .capture: L("Ekran görüntüsü ve kayıt", "Screenshots and recording")
        case .sound: L("Ses ve mikrofon", "Sound and microphone")
        case .windows: L("Pencereler", "Windows")
        case .system: L("Sistem", "System")
        case .dev: L("Geliştirici", "Developer")
        case .scripts: L("Betikler ve kestirmeler", "Scripts and shortcuts")
        case .tools: L("Araçlar", "Tools")
        }
    }

    /// One word on the right of a row.
    var short: String {
        switch self {
        case .nabiz: "Nabız"
        case .ai: "AI"
        case .time: L("Zaman", "Time")
        case .capture: L("Ekran", "Screen")
        case .sound: L("Ses", "Sound")
        case .windows: L("Pencere", "Window")
        case .system: L("Sistem", "System")
        case .dev: L("Geliştirici", "Developer")
        case .scripts: L("Betik", "Script")
        case .tools: L("Araç", "Tool")
        }
    }

    /// From a row's id ("cmd:timer-5", "win:leftHalf", "tool:ip").
    static func of(_ id: String) -> CommandGroup {
        func starts(_ prefixes: String...) -> Bool { prefixes.contains { id.hasPrefix($0) } }
        if starts("cmd:ai-", "aicmd:") { return .ai }
        if starts("cmd:timer", "cmd:pomodoro", "cmd:focus", "cmd:keepAwake", "cmd:sleep", "cmd:calendar") { return .time }
        if starts("cmd:capture", "cmd:shot", "cmd:rec-", "cmd:download", "cmd:qr") { return .capture }
        if starts("cmd:mic", "cmd:dictation", "cmd:volume", "audio:", "bt:") { return .sound }
        if starts("win:", "layout:", "layoutset:") { return .windows }
        if starts("sys:", "kbd:") { return .system }
        if starts("cmd:port-") { return .dev }
        if starts("script:", "shortcut:") { return .scripts }
        if starts("tool:") { return .tools }
        return .nabiz
    }
}

/// A few plain words under a command's name saying what it does, for names that don't say it on their own.
enum CommandHelp {
    static func text(for id: String) -> String? {
        if let exact = exact[id] { return exact }
        if id.hasPrefix("cmd:timer-"), id != "cmd:timer-off" { return L("bitince ses ve bildirim", "a sound and a notification when it ends") }
        if id.hasPrefix("cmd:focus-"), id != "cmd:focus-off" { return L("sohbet ve sosyal uygulamaları gizler", "hides chat and social apps") }
        if id.hasPrefix("cmd:sleep-"), id != "cmd:sleep-off" { return L("film ya da müzikle uyurken", "for falling asleep to a film or music") }
        if id.hasPrefix("cmd:keepAwake-"), id != "cmd:keepAwake-off" { return L("Mac ve ekran uyumaz", "the Mac and display stay awake") }
        if id.hasPrefix("win:") { return L("öndeki pencere", "the window in front") }
        if id.hasPrefix("layout:") { return L("kaydettiğin pencere yerleşimi", "a window layout you saved") }
        if id.hasPrefix("layoutset:") { return L("birkaç pencereyi birden yerleştirir", "places several windows at once") }
        if id.hasPrefix("shortcut:") { return L("Kestirmeler uygulamasından", "from the Shortcuts app") }
        return nil
    }

    private static let exact: [String: String] = [
        "cmd:clipboard": L("kopyaladıkların; birini seç, yapıştırılsın", "what you copied; pick one to paste it"),
        "cmd:note": L("Komuta'da notların, listesiyle", "your notes in Komuta, with their list"),
        "cmd:todos": L("her nottaki yapılacaklar bir arada", "every note's to-dos in one place"),
        "cmd:note-new": L("boş bir not açar", "opens an empty note"),
        "cmd:panel": L("menü çubuğundaki Nabız penceresi", "Nabız's window in the menu bar"),
        "cmd:history": L("işlemci, bellek ve AI kullanımı zaman içinde", "CPU, memory and AI use over time"),
        "cmd:komuta": L("günün, Mac'in, şirketlerin ve sohbetin tek pencerede", "your day, Mac, companies and chat in one window"),
        "cmd:schedules": L("belli saatlerde kendiliğinden çalışan işler", "jobs that run on their own at set times"),
        "cmd:help": L("tüm özellikler ve kısayollar", "every feature and shortcut"),
        "cmd:shelf": L("dosyaları bırak, sonra istediğin yere sürükle", "drop files here, drag them where they go later"),
        "cmd:menubar-hider": L("fazla simgeleri bir okun arkasına saklar", "tucks extra icons behind an arrow"),
        "cmd:ai-chat": L("ayrı pencerede, uzun sohbet", "a longer chat in its own window"),
        "cmd:ai-ask": L("sorunu yaz, cevap burada gelir", "type a question, the answer shows here"),
        "cmd:pomodoro": L("çalış, sonra mola; süre menü çubuğunda", "work, then a break; the time shows in the menu bar"),
        "cmd:pomodoro-skip": L("molaya ya da çalışmaya hemen geç", "go to the break or the work now"),
        "cmd:capture-area": L("sürükleyerek seç, panoya kopyalanır", "drag to pick it, it's copied"),
        "cmd:capture-window": L("tıkladığın pencere panoya kopyalanır", "the window you click is copied"),
        "cmd:capture-screen": L("panoya kopyalanır", "copied to the clipboard"),
        "cmd:capture-areaFile": L("sürükleyerek seç, dosya olarak kaydedilir", "drag to pick it, saved as a file"),
        "cmd:capture-screenFile": L("dosya olarak kaydedilir", "saved as a file"),
        "cmd:capture-timed": L("önce bir menüyü açacak kadar zaman", "time to open a menu first"),
        "cmd:capture-text": L("seçtiğin alandaki yazı panoya kopyalanır", "the words in the area you pick are copied"),
        "cmd:capture-previous": L("son seçtiğin alan, aynı yerden", "the last area again, in the same place"),
        "cmd:capture-scrolling": L("aşağı kaydırdıkça sayfanın tamamını çeker", "takes the whole page as you scroll down"),
        "cmd:shot-clipboard": L("ok, yazı, bulanıklaştırma ekle", "add arrows, text, blur"),
        "cmd:shot-open": L("ok, yazı, bulanıklaştırma ekle", "add arrows, text, blur"),
        "cmd:rec-start": L("ekran, pencere ya da alan; sonra düzenle", "the screen, a window or an area; edit it after"),
        "cmd:rec-latest": L("düzenle, dışa aktar", "edit and export it"),
        "cmd:download": L("önce YouTube, X, Instagram… bağlantısını kopyala", "copy a YouTube, X, Instagram… link first"),
        "cmd:qr": L("QR resmi panoya kopyalanır", "the QR picture is copied"),
        "cmd:mic": L("tüm uygulamalarda", "in every app"),
        "cmd:dictation": L("konuş, imlecin olduğu yere yazılsın", "speak, and it types where the cursor is"),
        "cmd:calendar": L("Takvim uygulamasında açar", "opens the Calendar app"),
        "sys:displayOff": L("Mac çalışmaya devam eder", "the Mac keeps running"),
        "sys:hideOthers": L("yalnız öndeki uygulama kalır", "only the app in front stays"),
        "sys:quitAll": L("Finder ve Nabız açık kalır; önce sorar", "Finder and Nabız stay; asks first"),
        "sys:emptyTrash": L("geri alınamaz; önce sorar", "can't be undone; asks first"),
        "sys:restart": L("önce sorar", "asks first"),
        "sys:shutDown": L("önce sorar", "asks first"),
        "sys:logOut": L("önce sorar", "asks first"),
    ]
}

/// What the launcher understands, shown by example: typed out in the empty field, and listed under "=".
enum LauncherExamples {
    /// Typed into the empty search one after another, each with what it does.
    static let typed: [(text: String, does: String)] = [
        ("Safari", L("uygulama açar", "opens an app")),
        ("12 * 8 + 4", L("hesaplar", "does the maths")),
        ("100 USD", L("kuru çevirir", "converts currency")),
        ("5 km mi", L("birim çevirir", "converts units")),
        (L("25 dk", "25 min"), L("zamanlayıcı kurar", "sets a timer")),
        (L(":kalp", ":heart"), L("emoji bulur", "finds an emoji")),
        (L("/rapor", "/report"), L("dosya bulur", "finds a file")),
        (L("> kilit", "> lock"), L("yalnız komutları gösterir", "shows only commands")),
        (L("pano", "clipboard"), L("kopyaladıklarını açar", "opens what you copied")),
        ("#ff8800", L("rengi başka biçimlere çevirir", "converts a colour")),
    ]

    /// The signs a search can start with, as the empty launcher explains them.
    static let signs: [(sign: String, symbol: String, title: String, does: String)] = [
        ("=", "equal.circle", L("Hesapla ve çevir", "Calculate and convert"), L("= ile başla: 12 * 8, 100 USD, 5 km mi", "start with =: 12 * 8, 100 USD, 5 km mi")),
        (">", "chevron.right.circle", L("Bütün komutlar", "Every command"), L("> ile başla: türlerine göre listelenir", "start with >: listed by kind")),
        ("/", "doc.text.magnifyingglass", L("Dosya bul", "Find a file"), L("/ ile başla, sonra dosyanın adı", "start with /, then the file's name")),
        (":", "face.smiling", L("Emoji bul", "Find an emoji"), L(": ile başla, ör. :kalp", "start with :, like :heart")),
        ("?", "sparkles", L("AI'a sor", "Ask AI"), L("? ile başla, sonra sorun", "start with ?, then your question")),
    ]

    /// Under "=" before anything was calculated.
    static let maths: [(text: String, does: String)] = [
        ("12 * 8 + 4", L("dört işlem", "plain maths")),
        ("200 + %18", L("yüzde ekle ya da çıkar", "add or take off a percentage")),
        ("100 USD", L("kur çevirir", "converts currency")),
        ("5 km mi", L("birim çevirir", "converts units")),
        ("37 c", L("sıcaklık çevirir", "converts temperature")),
        ("2 gb mb", L("dosya boyutu çevirir", "converts file sizes")),
    ]
}
