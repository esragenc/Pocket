# Pocket

Slogan: **What's in my Pocket**

Kişisel bütçe, harcama takibi ve borç planı uygulaması. Tek kullanıcı (Esra), iOS, SwiftUI. Sunucu yok, login yok, veritabanı yok. Tek dış servis: kur için Frankfurter (salt okuma).

Yol haritası, özellik listesi, finans algoritması ve renk paleti: https://claude.ai/artifact/6j3BpxgAcuUgn7ZSJ7PGhF

## Çalışma şekli: hem öğret hem yaz

Esra daha önce Swift yazmadı; React Native / TypeScript biliyor. Bu projede kodu Claude yazar, Esra okuyarak Swift öğrenir. Her oturumda:

- Yeni bir Swift veya SwiftUI kavramı ilk kez kullanıldığında sohbette 2-4 cümleyle açıkla: ne, neden burada, TypeScript/React karşılığı varsa bir cümleyle. Aynı kavramı ikinci kez açıklama.
- Kod içinde `// NOT:` ile başlayan kısa öğretici yorumlar kullan, sadece kavramın ilk geçtiği yerde. Ne yaptığını değil neden böyle yapıldığını yaz.
- Her özellik bittiğinde "Bu adımda öğrendiklerin" başlığıyla 3-5 maddelik özet ver.
- Alternatifi olan kararlarda (struct/class, @State/@Binding, protocol/closure) seçimi ve nedenini bir cümleyle söyle.
- Esra "neden" diye sorarsa dilin ya da framework'ün tasarım gerekçesini anlat, sadece "böyle yapılır" deme.
- Yanıtlar Türkçe. Kod, tip ve dosya adları İngilizce.

## Mimari

Üç hedef (target), tek Xcode projesi:

```
Pocket/
  PocketCore/        Saf Swift. UI yok, Foundation dışında import yok.
    Models/          Profile, Expense, Category, Income, FixedExpense, Debt, QuickTemplate,
                     SpendingPlan (döngü planı), Envelope (zarf), CategoryTarget, MonthlyReport
    Repository/      PocketRepository (protokol), LocalJSONRepository, InMemoryRepository
    Finance/         BudgetEngine, EnvelopeAllocator, DebtSimulator, SalaryCycle, ReportBuilder
    Formatting/      Money, DateFormatting
  PocketApp/         SwiftUI uygulama
    App/             PocketApp.swift, AppState
    DesignSystem/    Theme (renk, font, spacing tokenları), ortak bileşenler
    Features/        Onboarding, Home, AddExpense, Envelopes, Payments, Debts, Report, History, Profile
  Pocket/Shared/     Uygulama + widget ortak: SharedStorage (App Group), Intents (AppIntent, Siri, DeepLink)
  Widgets/           WidgetKit: TodayWidget, LockScreenWidget, AddExpenseControl (iOS 18)
  PocketCoreTests/   Finance ve Repository için unit testler
```

- Mantık her zaman `PocketCore`'da. View içinde hesap yapılmaz. Bu ayrım ileride Android (Kotlin) portunu kolaylaştırmak için.
- iOS 17+ hedef. State yönetimi `@Observable` ile (ObservableObject değil). Tek kaynak: `AppState`, Environment ile dağıtılır.
- Feature klasörü içinde `XView.swift` ve gerekiyorsa `XViewModel.swift`. ViewModel sadece view'a özgü sunum mantığı tutar.
- Her View için `#Preview` yazılır, örnek veri `PreviewData` içinden gelir.

## Veri

- Ekranlar veriye asla doğrudan ulaşmaz. Akış: View → AppState → `PocketRepository` (protokol) → somut depo. Protokol fonksiyonları `async throws`, uzak API çağrısı gibi tasarlanır (`expenses(in cycle:)`, `save(_ expense:)`, `plan(for cycle:)`, `report(for cycle:)`). İleride CloudKit ya da Supabase geçişi sadece yeni bir repository sınıfı demek; View ve AppState değişmez.
- İlk sürüm `LocalJSONRepository`: App Group container'ında (`group.com.whatsinmypocket.pocket`) dosyalar. Widget aynı dosyaları okur.
- Dosya düzeni: `profile.json`, `categories.json`, `debts.json`, `templates.json` küçük ve her zaman bellekte; `months/YYYY-MM.json` döngü başına plan + zarflar + harcamalar + kapanış raporu. Açık ay bellekte, geçmiş aylar istek üzerine okunur.
- `InMemoryRepository` test ve `#Preview` için; sahte veri `PreviewData` içinden.
- Yazma atomik: önce geçici dosyaya, sonra `replaceItemAt`.
- Format platform bağımsız: tarihler ISO 8601 string, para `Int` kuruş (`Money` tipi), Apple'a özgü tip yok, her kayıtta `schemaVersion`.
- Ay döngüsü maaş gününden başlar (`SalaryCycle`); Esra için ayın 1'i. İlk açılışta sorulur, Profil'den değişir. Haftalar döngü başından 7'şer gün sayılır.
- Bütçe modeli: gelir − sabit giderler − borç ödemeleri − planlı ek harcamalar = kalan. Kalan zarflara (`Envelope`) bölünür; varsayılan şablon Temel ihtiyaçlar / Keyif / Birikim, kullanıcı değiştirir. Her zarfın aylık, haftalık, günlük kalanı hesaplanır. Döngü başında "bu ay planlı ek harcama var mı?" sorulur; döngü sonunda `MonthlyReport` üretilir ve saklanır.
- Kategori hedefi (`CategoryTarget`): tutar + `recurrence` (.monthly ya da .once(cycle)). Hedef, kategorinin bağlı olduğu zarfın içinden pay ayırır.
- Ortak kategori: `Category.sharing` (nil ya da `SharingRule` = kişi sayısı veya yüzde). Harcama her zaman tam tutarla saklanır (`amount`), bütçeye `myShare` düşer; harcama bazında `sharingOverride` ile kapatılabilir. Ortak harcamada `paidBy` (.me varsayılan, .other) tutulur: ben aldıysam karşı taraf bana payını borçlanır, o aldıysa ben ona. `SettlementBalance` bu farkı tek sayı olarak hesaplar, "ödendi" ile sıfırlanır ve rapora girer.
- Giriş ekranı ilkesi: her ek seçenek (ortak/kim aldı, taksit, not) varsayılanla gelir ve tek kaydırma ya da tek dokunuşla değişir. Harcama kaydetmek için zorunlu adım sadece tutar ve kategori.

## Kod standartları

- Swift API Design Guidelines. Açık ve okunur isimler, kısaltma yok.
- Varsayılan `private`; dışarı açılan her şey bilinçli olsun.
- Force unwrap (`!`) ve `try!` yok. `guard let` ile erken çık.
- Singleton yok. Bağımlılıklar init'ten veya Environment'tan gelir.
- Tekrar eden her şey ortak: para formatı `Money.formatted`, tarih `DateFormatting`, boşluklar `Spacing`, renkler `Theme.Color`, köşe yarıçapları `Radius`. View'larda sabit sayı ve ham hex yok.
- Ortak bileşenler `DesignSystem/Components` altında: `AmountText`, `PillButton`, `Card`, `ProgressRing`, `CategoryChip`. Üç kez benzer view yazılıyorsa bileşen çıkar.
- Fonksiyonlar kısa, tek iş. 40 satırı geçen view body parçalanır.
- `PocketCore` için her finans fonksiyonunun testi yazılır. Önce test, sonra implementasyon tercih edilir.
- Yorum sadece "neden" için. Kod ne yaptığını isimleriyle anlatır.
- Para birimi: `Profile.currencyCode` ana birim (GBP/TRY/EUR/USD; Esra GBP kullanır). Gelir, sabit gider ve borç kayıtları isteğe bağlı `currencyCode` taşır (nil = ana birim); toplamlar `Profile.converter` ile ana birime çevrilir. Harcama `amount` ana birimde, fişteki yabancı tutar `originalAmount/originalCurrency`. Kurlar `FrankfurterRateProvider` (ECB, ücretsiz, anahtarsız) ile açılışta ve 12 saatte bir çekilir; bu uygulamanın tek ağ çağrısıdır. Testler `StaticRateProvider` kullanır.
- Yerelleştirme: iki dil, Türkçe (varsayılan) ve İngilizce. Tüm metinler `String(localized:)` ile String Catalog'dan (`Localizable.xcstrings`), koda ham Türkçe metin yazılmaz. Para ve tarih cihaz `Locale`'ine göre biçimlenir; para birimi ayarlardan seçilir, varsayılan TRY.

## Tasarım sistemi

Açık mod: pastel set (sis mavisi #DDE6F0, adaçayı #D8E6D2, limon #F1F6B8, antrasit #202124, inci beyazı #F7F7FA) ve lacivert vurgu; referans 9 Ekim'de Esra'nın paylaştığı UI görseli. Gece modu: lacivert üzerine krem ve adaçayı (değişmedi).

| Token | Açık mod (pastel set) | Gece modu |
|---|---|---|
| background | #F7F7FA inci beyazı | #1A2140 lacivert |
| surface | #FFFFFF | #242C52 |
| surfaceRaised | #EEF1F6 | #2A3358 |
| line | #E3E7EE | #2E3760 |
| textPrimary | #202124 antrasit | #EFE6D3 |
| textSecondary | #6E7686 | #B4A98F |
| accent | #3B4A7A lacivert | #B4BE7A adaçayı |
| accentDeep | #24305E | #C9D49A |
| accentSoft | #DDE6F0 sis mavisi | #343D3A |
| accentButton / onAccentButton | #F1F6B8 limon / #202124 | #B4BE7A / #1A2140 |
| fab / onFab | #202124 / #F1F6B8 | #B4BE7A / #1A2140 |

Kategori renkleri (açık dolgu + koyu metin çiftleri): mauve #B1777B, blossom #F2D3D0, pastel blue #C1DBE8, wedgewood #A5BDD5, pond #8DB2A2, caramel #E1C781, soft terracotta #D98466, cognac #80582F, oxblood #6B2E3A, burgundy #43302E, classic blue #19305E, pink lavender #C9A1B0, kort mavisi #7D82B4.

- Renkler `DesignSystem/Theme.swift` içinde `Color(light:dark:)` çiftleri olarak; view'larda yalnızca `Theme.xxx` ve `Theme.colors(for:)`.
- Font: sistem (SF), büyük rakamlar `.rounded` ve `monospacedDigit()`.
- İkonlar SF Symbols.
- Giriş ekranı Oasis su takibi referansı: halka (ay harcanan %), büyük rakam (bugün kalan), hızlı seçim chip'leri, tek büyük ekle butonu.
- Animasyon SwiftUI'nin kendi araçlarıyla: `withAnimation`, `contentTransition(.numericText())`, `matchedGeometryEffect`. Harici kütüphane yok.
- Her kayıtta haptic (`sensoryFeedback`).

## İş akışı

- Proje dosyası XcodeGen ile üretilir: `xcodegen generate` (project.yml tek kaynak; .xcodeproj git'e girmez).
- Çekirdek testleri: `cd Packages/PocketCore && swift test` (simülatör gerekmez).
- Simülatör derlemesi: `xcodebuild -project Pocket.xcodeproj -scheme Pocket -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build CODE_SIGN_IDENTITY="-" build`. Ad-hoc imza (`-`) App Group entitlement'ını gömer; `CODE_SIGNING_ALLOWED=NO` ile widget veri paylaşımı çalışmaz.
- Kurulum: `xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Pocket.app && xcrun simctl launch booted com.whatsinmypocket.pocket`.
- Ortam: macOS 27 + Xcode 27 (13 Ekim 2026'da güncellendi; Xcode 16.2 bu macOS'ta asset catalog derleyemiyordu). Uygulama ikonu `Pocket/Resources/Assets.xcassets` içinde, açık/koyu sürümlü.
- TestFlight: `scripts/testflight.sh <ISSUER_ID>` arşivi alır ve App Store Connect'e yükler. API anahtarı `~/.private_keys/AuthKey_*.p8` (Admin rolü; App Manager bulut imzaya yetmiyor). Cihaz ve capability kayıtları için `scripts/asc_api.py`. İlk build 13 Ekim 2026'da yüklendi (1.0, build 1). Her yüklemede `CURRENT_PROJECT_VERSION` artırılır.
- Git: dallar `dev` → `staging` → `prod`. Günlük iş `dev`'de; `staging` TestFlight, `prod` yayın. Uzak: github.com/esragenc/Pocket (özel). Commit mesajları Türkçe, kısa; her commit derlenir halde.
- Bir özellik bitti demeden önce derle ve simülatörde çalıştırıp bak.
- Küçük adımlar. Her adım derlenir halde bırakılır.
- Özellik listesi artifact sayfasında; madde ekleme/çıkarma ArtifactData ile, yeni task açılmaz.
- Yeni fikir gelince "3 saniyede giriş" ilkesiyle tartılır. Kapsam dışı: banka entegrasyonu, fiş OCR, çoklu para birimi, paylaşımlı cüzdan, yatırım.
