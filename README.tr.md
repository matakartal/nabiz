<div align="center">

<img src="Resources/AppIcon-1024.png" width="112" alt="Nabız simgesi">

# Nabız

**Mac için ücretsiz, açık kaynak sistem izleyici ve geliştirici araçları.**

Menü çubuğundan Mac'i neyin yorduğunu gör, bir portu hangi işlemin kullandığını bul ve
Claude, Codex ya da Gemini limitlerini takip et. Başlatıcı, pano geçmişi, ekran görüntüsü düzenleme ve ekran kaydı da var.

<a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/matakartal/nabiz?label=%C4%B0ndir&color=1DB954&style=for-the-badge&logo=apple&logoColor=white" alt="Nabız'ı indir"></a>

[English](README.md) · [简体中文](README.zh-CN.md) · [X'te takip et: @mehmetatakartal](https://x.com/mehmetatakartal)

<br>

<img src="docs/hero.jpg" alt="Nabız: menü çubuğu, panel, AI sohbet penceresi ve başlatıcı">

</div>

## Bir dakikada dene

1. [Son DMG'yi indir](../../releases/latest) veya [Homebrew ile kur](#kurulum). macOS 14 ve üstünde, Apple silicon ve Intel Mac'lerde çalışır.
2. Menü çubuğundaki Nabız simgesinden işlemciyi, belleği, pili ve çözüm önerilerini gör.
3. **⌃⌥Space** ile başlatıcıyı açıp `:3000` yaz. O portu kullanan işlem görünür. **⌃⌥S** ile ekran görüntüsü alıp üzerine not ekleyebilirsin.

## AI ile üretenler için

Sen yazıyorsun, ajanlar kuruyor, Mac'in sessizce doluyor. Nabız bu çalışma şekline ayak uydurur:

- **Unutulan sunucular ve port çakışmaları:** ajanların açtığı her sunucu projesi ve portuyla; tek tıkla durdur ya da
  `:3000` yazıp portu kimin tuttuğunu gör. Claude Code ve Cursor da **MCP** ile sorar, ikinci sunucu açmaz.
- **AI limitlerin bitmeden:** Claude, Codex ve Gemini limitleri menü çubuğunda; hızlı biterken uyarı. Claude Code'un
  durum satırında da: hesabın 5 saatlik ve haftalık limiti, bugünkü ve oturumdaki maliyet (Ayarlar → AI limitleri →
  **Ayarı kopyala**, sonra `~/.claude/settings.json` dosyasına ekle).
- **Ajanların bıraktığı dağınıklık:** bitmiş worktree'ler, build klasörleri, eski `node_modules`, fazla simülatörler —
  boyutlarıyla listelenir, sorulmadan silinmez.
- **Yayınla ve göster:** notarize bitince bildirim, oklu ekran görüntüleri ve yakınlaşan, paylaşmaya hazır ekran
  kayıtları.

## Neler var

- **Panel:** menü çubuğunda CPU, RAM, GPU, ağ, disk, pil, AI limiti, piyasa ya da döviz. Canlı grafikler. Bellek
  dolunca neyin doldurduğunu söyler ve en çok yer açan adımı tek tuşla yapar. Geçmiş, harici ekran parlaklığı,
  takvim, Hyperliquid piyasaları, herkese açık bir adresten salt okunur Hyperliquid pozisyonları (likidasyona yaklaşınca
  uyarı) ve döviz kurları da burada. Üstte CPU, RAM ve GPU'nun yanında bir piyasanın son 24 saati (varsayılan BTC). İstersen Dock'ta da görünür.
- **Komuta:** günün tek pencerede. Panelin dört kare düğmesinden, menü çubuğu simgesine sağ tıklayıp, başlatıcıda
  "komuta" yazıp, Dock'tan ya da her sabah kendiliğinden açılır.
  - **Genel bakış:** günün birkaç cümlede özeti, hızlı araçlar (Pomodoro, uyanık kal, ekran görüntüsü, pano…), tek
    tuşla çözülen "Seni bekleyenler", hayat, şirketler, Mac, para, AI ve projeler yan yana.
  - **Şirketler** ve ürünleri: tarihli işler, toplantılar ve kararlar, kendi klasöründeki belgeler (bitiş tarihiyle),
    tek tıkla kopyalanan vergi numarası ve IBAN'lar, bağlantılar, kişiler ve notlar. Mac'te, şifreli.
  - **Notlar ve yapılacaklar:** Bear gibi okunan Markdown notlar; bütün yapılacaklar tek yerde, gün, saat ve önceliği
    yazarak ("faturayı öde yarın 10:00 !") ve hatırlatmayla.
  - **Takvim:** saat ızgarasında gün ve hafta, ay ve liste; boş zaman ve yazarak hızlı ekleme.
  - **Sağlık:** her alışkanlığın yılın tamamıyla, ekran süresi, uyku, su ve kilo yanında; haftalık rapor.
  - **Okuma:** günlük planla Kur'an, Tevrat ve İncil. Kaldığın ayette açılır; dört renkle işaretle, altını çiz, yer imi
    ve not ekle, hepsini "Notlarım"da topla, bir ayeti sayfanın yanındaki AI ile konuş.
  - **Araçlar** ve her sayfada her şeyi bulan **arama**.
- **Hava durumu:** şehrinde şu an, yaklaşan yağmur, gün doğumu/batımı ve önümüzdeki günler. Konum izni istemez;
  sıcaklık istersen menü çubuğunda da durur.
- **Cihaz içi AI:** varsayılan olarak Apple'ın modeli çalışır: ücretsiz, hesap istemez, hiçbir şey Mac'ten çıkmaz,
  internetsiz de çalışır (Apple Intelligence, macOS 26). Sohbetlere ad verir ve sıradaki mesajını önerir.
- **AI sohbet (⌃⌥I, Komuta'da):** istersen Claude, Codex, Grok ya da Gemini'ye kendi aboneliğinle geç. Claude, Codex
  ve Grok gerekince web'de arar ve kaynak gösterir. Modelin yanındaki **Nabız** düğmesi açıkken Claude ve Codex
  şirketlerine, notlarına, takvimine ve bu Mac'e salt okunur bakabilir; kapalıyken sıradan bir AI gibi cevap verir. Sabitlenmiş sohbetler, klasörler, arama (⌘K), görsel ve PDF, yan sohbet,
  alıntı, dallanma. Sohbetler şifreli saklanır. Hızlı soru (⌃⌥A), dikte (⌃⌥D) ve AI limitleri.
- **Ekran görüntüsü (⌃⌥S):** ok, kutu, yazı, numara, bulanıklaştırma, kırpma ve renkli çerçeve.
- **Ekran kaydı (⌃⌥R):** imleci yumuşatan, tıkladığın yere yakınlaşan, altyazıyı Mac'te çıkaran editör; 4K'ya kadar
  MP4 ya da GIF.
- **Başlatıcı (⌃⌥Boşluk):** uygulama, dosya, komut, hesap ve çeviri (`100 usd`, `5 bin tl`), parçacıklar, pano
  geçmişi (⌃⌥V), ses ve Bluetooth, her satıra kendi kısayolun.
- **Geliştiriciler için:** portlar (`:3000`), çalışan sunucular (telefonda QR ile aç), projeler ve gönderilmemiş
  commit'ler, Homebrew paketlerini Terminal açmadan tek tıkla güncelleme, Docker, simülatörler, sorarak yapılan temizlik, notarize takibi ve MCP sunucusu. Çalışan bütün Claude Code
  oturumları izin bekleyenler önde listelenir; bugün ve bu hafta kaç token kullandığın ve API fiyatıyla ne tuttuğu
  oturum, proje ve modele göre görünür; bir hesap dolarken diğer hesapla tek tıkla yeni CLI oturumu açılır.
- **Günlük araçlar:** Pomodoro ve odak modu, uyanık kal, zamanlayıcı, notlar (⌃⌥M), pencere düzenleri (klavyeden yarım, çeyrek, üçte bir ya da bütün pencereleri dizme), Hyper tuşu (Caps Lock), seçili metnin üstünde eylem çubuğu, sürüklerken sallayınca açılan dosya rafı, renk al,
  ekrandan metin oku, hız testi, şifre üret, zamanlanmış görevler ve yedek.

<p align="center">
  <img src="docs/komuta.png" width="620" alt="Komuta: bir şirket sayfası">
</p>

<p align="center">
  <img src="docs/panel.png" width="300" alt="Panel">
  &nbsp;
  <img src="docs/tools.png" width="300" alt="Araçlar">
</p>

## Kurulum

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz && brew trust matakartal/nabiz && brew install --cask matakartal/nabiz/nabiz
```

Ya da:

1. [Releases](../../releases/latest) sayfasından `Nabiz-x.y.z.dmg` dosyasını indir.
2. Aç ve Nabız'ı Programlar klasörüne sürükle.
3. Nabız'ı aç; kısa bir karşılama ekranı her şeyin yerini gösterir.

Sürümler imzalı ve Apple onaylıdır, uyarısız açılır. Yeni sürüm çıkınca panelde **Güncelle** düğmesi belirir.
macOS 14 veya üstü gerekir; Apple Silicon ve Intel'de çalışır.

## Gizlilik

Mac'inle ilgili her şey Mac'in içinde ölçülür; analitik ve hesap yoktur. İnternete yalnızca şunlar için çıkar:
döviz kurları, Hyperliquid fiyatları (adres girersen yalnızca o adresle pozisyonların), hava durumu (yalnızca şehrin koordinatları), güncelleme kontrolü, okuma için indirdiğin kitaplar (Nabız'ın kendi GitHub sayfasından, yalnızca İndir'e basınca), açtığın AI sağlayıcılarının kendi sunucuları (sohbetteki **Nabız** düğmesi açıksa, Nabız'ın salt okunur araçlarıyla
okuduğunu da oraya gönderir; okumada sorduğun ayet, seçtiğin sözler ve notların da gider) Homebrew'un kendi sunucuları (yalnızca Şimdi bak'a ya da Güncelle'ye basınca, ya da açarsan günde bir kez) ve senin
istediğin işler (web araması, video indirme, hız testi). Apple'ın cihaz içi modeli Mac'ten hiç çıkmaz. Pano geçmişi
ve AI sohbetleri diskte şifrelidir.

## Geliştiren

**Mehmet Ata Kartal** — güncellemeler için [X'te @mehmetatakartal](https://x.com/mehmetatakartal).

Nabız ücretsiz. Kripto alım satımı yapıyorsan [Bybit'e referans bağlantımla](https://www.bybit.com/register?affiliate_id=971&group_id=971&group_type=1) kaydolarak gelişimine destek olabilirsin
(referans bağlantısıdır; sana ek bir maliyeti yoktur).

## Lisans

Nabız [GNU GPL v3 veya sonrası](LICENSE) lisanslı özgür yazılımdır: kullan, incele, değiştir, paylaş — ondan türeyip
dağıtılan her şey de GPL ile açık kalır. Ad ve simge lisansa dahil değildir; fork'lar kendi adını ve simgesini kullanır
([TRADEMARK.md](TRADEMARK.md)).

© 2026 Mehmet Ata Kartal.
