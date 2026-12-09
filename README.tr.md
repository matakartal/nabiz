<div align="center">
<img src="Resources/AppIcon-1024.png" width="96" alt="Nabız uygulama simgesi">

# Nabız

**Mac’in menü çubuğunda sistem izleyici, geliştirici araçları ve hızlı işlemler.**

Mac’i neyin yavaşlattığını, bir portu hangi işlemin kullandığını ve AI limitinden ne kadar kaldığını gör. Aynı uygulamayla ekran kaydı al, PDF imzala veya notlarını aç.

**Ücretsiz ve açık kaynak · macOS 14 ve üstü · Apple silicon ve Intel**

[İndir](../../releases/latest) · [Kurulum](#kurulum) · [Özellikler](#neler-yapabilirsin) · [Gizlilik](#gizlilik) · [English](README.md) · [简体中文](README.zh-CN.md)

<img src="docs/hero.jpg" alt="Nabız sistem paneli, menü çubuğu, AI sohbeti ve klavyeyle açılan başlatıcı">
</div>

## Kurulum

[Son sürümden](../../releases/latest) DMG dosyasını indir ve Nabız’ı Uygulamalar klasörüne sürükle. Sürümler imzalı ve Apple tarafından noter onaylıdır. Güncellemeler menü çubuğu panelinde görünür.

Homebrew ile kurmak için:

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz
brew trust matakartal/nabiz
brew install --cask matakartal/nabiz/nabiz
```

Nabız’ı aç ve menü çubuğundaki simgesine tıkla. **⌃⌥Space** ile başlatıcıyı açıp `:3000` yazarak portu kullanan işlemi bulabilir, `5 km mi` yazarak kilometreyi mile çevirebilirsin. Kısayolları Ayarlar’dan değiştirebilirsin.

## Neler yapabilirsin

| İşin | Nabız’da nerede? |
| --- | --- |
| Mac’i neyin yavaşlattığını bul | **Sistem paneli.** İşlemci, bellek, GPU, ağ, disk ve pili canlı izle. Yüksek bellek kullanımı ve boşta çalışan simülatörler için önerilen adımları incele. |
| Açık sunucuları ve projeleri kontrol et | **Geliştirici araçları.** Portu ve sunucunun ait olduğu projeyi bul, Git dallarına ve gönderilmemiş commit’lere bak, eski derleme dosyalarını silmeden önce incele ve Homebrew güncellemelerini yönet. |
| AI limitini ve bekleyen oturumları gör | **AI limitleri.** Claude, Codex ve Gemini limitlerini takip et. Onayını bekleyen Claude Code oturumlarını, token sayısını ve tahmini API maliyetini gör. |
| Uygulama, dosya veya kopyaladığın metni bul | **Başlatıcı ve pano.** Uygulama, dosya ve kısayolları aç, birim çevir, JSON biçimlendir, kopyaladığın iki metni karşılaştır veya pano geçmişine dön. |
| Bir işlemi kaydet veya göster | **Ekran görüntüsü ve kayıt.** Görüntüye ok, adım numarası veya bulanıklaştırma ekle. Ekranı veya pencereyi ses ve kamerayla kaydet, tıklamalara yakınlaştırma ve altyazı ekle, MP4 ya da GIF olarak dışa aktar. |
| PDF, görsel veya video düzenle | **Finder → Servisler → Nabız ile düzenle.** PDF düzenle ve imzala, taramaları aranabilir yap, görselleri dönüştür veya boyutlandır, videoyu kırp, toplu dosya adlarını önizle ve gerekirse geri al. |
| Gününü planla | **Komuta.** Takvimi, Markdown notlarını, yapılacakları, şirket kayıtlarını, alışkanlıkları ve okumalarını tek pencerede topla. Paneldeki dört kare düğmesinden aç. |

Panelde hava durumu, döviz kurları ve isteğe bağlı salt okunur Hyperliquid pozisyonları da var. Pomodoro, pencere düzeni, Mac’i uyanık tutma, yüzen notlar ve ekran metnini tanıma gibi araçların tamamına paneldeki **Neler yapabilir?** bölümünden bakabilirsin.

| Başlatıcı | Ekran görüntüsü düzenleyici |
| --- | --- |
| ![Geliştirici araçlarını gösteren başlatıcı](docs/launcher-dev.png) | ![İşaretleme araçlarıyla ekran görüntüsü düzenleyici](docs/screenshot-editor.png) |

## AI sohbeti

**⌃⌥I** ile Komuta’daki sohbeti aç. Apple Intelligence etkinse ve Mac’in macOS 26 veya üzerindeyse Apple’ın cihaz içi modeli çevrimdışı yanıt verebilir. Mevcut komut satırı araçların ve hesaplarınla Claude, Codex, Grok veya Gemini’yi de seçebilirsin. Claude, Codex ve Grok sohbeti internette arama yapıp kaynak gösterebilir.

Claude ve Codex sohbetindeki **Nabız** düğmesi, seçtiğin sağlayıcıya ilgili notları, takvim etkinliklerini ve proje durumunu salt okunur olarak açar. Sohbetlerde dosya ekleme, arama, klasör ve sabitleme desteği bulunur.

## Claude Code ve Cursor

**Ayarlar → MCP** bölümünden bağlantıyı aç. Claude Code, Claude Desktop ve Cursor yerel portları, çalışan sunucuları ve proje durumunu görebilir. [Claude Code için elle kurulum ve durum satırı ayarı](README.md#claude-code-and-cursor).

## Kısayollar

| Tuşlar | İşlem | Tuşlar | İşlem |
| --- | --- | --- | --- |
| ⌃⌥Space | Başlatıcı | ⌃⌥V | Pano geçmişi |
| ⌃⌥S | Ekran görüntüsü | ⌃⌥R | Ekran kaydı |
| ⌃⌥I | AI sohbeti | ⌃⌥A | AI’a hızlı soru |
| ⌃⌥M | Yüzen notlar | ⌃⌥D | Dikte |

## Gizlilik

Sistem ölçümleri ve dosya işlemleri Mac’inde yapılır. Nabız kullanım verisi toplamaz ve hesap açmanı gerektirmez. Pano geçmişi ve AI sohbetleri, Anahtar Zinciri’nde saklanan bir anahtarla şifrelenir. Yerel MCP bağlantısına yalnızca macOS kullanıcın erişebilir. Çökme raporu sen göndermeyi seçene kadar Mac’inde kalır.

Güncelleme kontrolleri ve istediğin okuma dosyaları GitHub’a bağlanır. Hava durumu seçtiğin şehrin koordinatlarını Open-Meteo’ya gönderir, döviz kurları Frankfurter’dan gelir, Hyperliquid yalnızca girdiğin açık adresle pozisyon sorgular. Etkinleştirdiğin AI sağlayıcıları limit sorgularını, bulut sohbeti mesajlarını ve paylaşmayı seçtiğin bağlamı alır. Homebrew, web araması, hız testi ve medya indirme ilgili işlem çalıştığında internete bağlanır.

Ekran kaydı, erişilebilirlik, mikrofon, konuşma, takvim ve Sistem Olayları gibi özellikler için macOS izin isteyebilir. Nabız yönetici yetkisi kullanmadan çalışır.

## Derleme ve katkı

Xcode 27+ (Swift 6.4) ile `./build.sh` uygulamayı derler, `swift test` testleri çalıştırır.

- [Sürüm notları](CHANGELOG.md) her sürümdeki yenilikleri listeler.
- [Destek](SUPPORT.md) soru sormak, hata bildirmek ve özellik önermek için başvuru noktasıdır.
- [Katkı rehberi](CONTRIBUTING.md) ve [tasarım kuralları](docs/DESIGN.md) projede nasıl çalışılacağını anlatır.
- [Güvenlik politikası](SECURITY.md) güvenlik açıklarını özel olarak bildirme yolunu gösterir.

Nabız’ı [Mehmet Ata Kartal](https://x.com/mehmetatakartal) geliştiriyor. Kaynak kod [GNU GPL v3 veya sonrası](LICENSE) lisanslıdır. Nabız adı ve simgesinin kullanımı için [marka kurallarına](TRADEMARK.md) bakabilirsin.

Geliştirmeyi desteklemek için yazarın [Bybit referans bağlantısını](https://www.bybit.com/register?affiliate_id=971&group_id=971&group_type=1) kullanabilirsin.

© 2026 Mehmet Ata Kartal.
