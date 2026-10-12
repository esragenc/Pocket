# Pocket

**What's in my Pocket.** Kişisel bütçe, harcama takibi, ödeme hatırlatıcısı ve borç planı. iOS 17+, SwiftUI, sunucu yok, veri telefonda.

- Bugün harcayabileceğin tek rakam, maaş günü döngüsü, zarflar (hedef giderler)
- Kategori hedefleri, ortak kategoriler ("ben aldım / o aldı"), taksitli harcama
- Sabit giderler, ödeme takvimi, yerel bildirimler
- Borçlar: kart asgarisi (BDDK kuralı), borçsuz tarih, çığ / kartopu, ek ödeme simülasyonu
- Ay sonu raporu ve geçmiş, yedek (JSON) ve CSV, Face ID kilidi
- Ana ekran / kilit ekranı widget'ları, Control Center, Siri kısayolu, deep link
- Çoklu para birimi (GBP, TRY, EUR, USD), ECB kuru otomatik
- Türkçe ve İngilizce

## Kurulum

```bash
brew install xcodegen
git clone git@github.com:esragenc/Pocket.git && cd Pocket
xcodegen generate
open Pocket.xcodeproj
```

`Pocket.xcodeproj` git'te değildir; `project.yml` tek kaynaktır. Dosya ekleyince `xcodegen generate` tekrar çalıştırılır.

Çekirdek testleri simülatörsüz çalışır:

```bash
cd Packages/PocketCore && swift test
```

## Dallar

| Dal | Amaç |
|---|---|
| `dev` | Günlük geliştirme; her özellik burada birikir |
| `staging` | TestFlight'a giden sürüm; `dev`'den alınır |
| `prod` | App Store / kendi cihaz; `staging`'den alınır, etiketlenir |

Akış: `dev` → `staging` → `prod`. Doğrudan `prod`'a commit yok.

## Kendi iPhone'una kurmak

1. Xcode → Settings → Accounts: kişisel Apple ID ekli olsun.
2. Projeyi aç; `project.yml` içindeki `DEVELOPMENT_TEAM` (kendi takım kimliğin) iki hedefe de otomatik uygulanır. Signing & Capabilities'de "Automatically manage signing" açık kalsın; Xcode App ID'leri ve App Group'u takımda kendisi kaydeder.
3. Bundle id'leri gerekirse kendine göre değiştir: `com.whatsinmypocket.pocket` ve `com.whatsinmypocket.pocket.widgets`. App Group kimliği `group.com.whatsinmypocket.pocket` her iki hedefte aynı kalmalı (`project.yml` → `entitlements`).
4. iPhone'u bağla, cihazı seç, **Run**. İlk seferde telefonda *Ayarlar > Genel > VPN ve Cihaz Yönetimi* altından geliştirici profiline güven ver.

Not: Ücretsiz "Personal Team" ile cihaza kurulabilir ama **App Groups** desteklenmez; widget'lar uygulamanın verisini göremez. Widget ve TestFlight için ücretli Apple Developer Program gerekir.

## TestFlight

1. `staging` dalında sürüm numarasını artır: `project.yml` → `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`, sonra `xcodegen generate`.
2. Xcode: **Product > Archive** → **Distribute App > TestFlight & App Store**.
3. App Store Connect'te uygulamayı oluştur (bundle id eşleşmeli), test grubuna kendini ekle.

## Uygulama ikonu

`Pocket/Resources/Assets.xcassets/AppIcon.appiconset` içine 1024×1024 PNG koy (Xcode'da sürükle-bırak yeterli).

## Yapı

```
Packages/PocketCore/   Saf Swift: modeller, finans motoru, depo, yedek, kur
Pocket/                SwiftUI uygulama (App, DesignSystem, Features, Shared, Resources)
Widgets/               WidgetKit uzantısı
project.yml            XcodeGen proje tanımı
CLAUDE.md              Mimari kararlar ve kod standartları
```
