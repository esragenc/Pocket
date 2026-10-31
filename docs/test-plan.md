# Pocket · Elle test listesi

Her sürümden önce (TestFlight'a yüklemeden) bu liste baştan sona geçilir. Rakamlar Örnek senaryo:
**maaş 90.000 ₺, sabit giderler 1.200 £, borçlar ₺, harcamalar £.** Kur örneği 1 £ = 66,49 ₺
(gerçek kur farklıysa beklenen sayılar aynı formülle yeniden hesaplanır).

Otomatik karşılığı: `cd Packages/PocketCore && swift test` → `MixedCurrencyScenarioTests` ve `CurrencyTests`.
Elle test, otomatik testin göremediği klavye, ekran ve kayıt akışını kapsar.

## 0. Hazırlık

- [ ] Profil › Sıfırla ile temiz başla (ya da simülatörde uygulamayı sil).
- [ ] Cihaz dili ve bölgesi: bir tur **Türkçe / Türkiye** (virgül ondalık), bir tur **İngilizce / Birleşik Krallık** (nokta ondalık). İki turda da aynı sonuç çıkmalı.
- [ ] İnternet açık (kur çekilecek). Ayrıca bir tur uçak modunda (bkz. bölüm 6).

## 1. Tutar alanı: yaz, sil, tekrar yaz

Her tutar alanında (ilk açılış maaş, sabit gider, borç, harcama tuş takımı, ödeme kaydet):

| Adım | Tuşlar | Beklenen (TR) | Beklenen (UK) |
|---|---|---|---|
| 1 | `9 0 0 0 0` | 90.000 | 90,000 |
| 2 | `⌫` | 9.000 | 9,000 |
| 3 | `⌫` | 900 | 900 |
| 4 | `0 0` | 90.000 | 90,000 |
| 5 | `⌫ 5` | 90.005 | 90,005 |
| 6 | Hepsini sil | boş, alan kilitlenmez | boş |
| 7 | `1 2 5 0 , 7 5` (TR) / `1 2 5 0 . 7 5` (UK) | 1.250,75 | 1,250.75 |
| 8 | `⌫ ⌫` | 1.250, | 1,250. |
| 9 | `⌫` | 1.250 | 1,250 |
| 10 | Üçüncü ondalık basamak yazmaya çalış | yazılmaz | yazılmaz |
| 11 | UK bölgede Türk klavyesiyle `8 0 , 5` | — | 80.5 |

- [ ] Hiçbir adımda tuş yutulmaz: her rakam tuşu tam bir rakam ekler, her silme tam bir rakam siler.
- [ ] Hızlı yazarken de (saniyede 4-5 tuş) aynı.
- [ ] Alanı kaydettikten sonra tekrar düzenlemeye açınca aynı sayı görünür; bir rakam silip geri yazınca kayıt aynı kalır.

## 2. İlk açılış (onboarding)

- [ ] Para birimi segmentinde **₺** seç; maaş alanına 90000 yaz → "90.000 ₺".
- [ ] Sabit giderler segmentinde **£** seç; 1200 yaz → altında "1 £ = 66,49 ₺ · 79.788 ₺" görünür (kur gelince).
- [ ] "Aylık harcanabilir" = 90.000 − 79.788 = **10.212 ₺**.
- [ ] Sıra değiştir: önce gideri £ ile gir, sonra maaş birimini değiştir → gider birimi **£ kalır**, 1.280 ₺'ye dönmez.
- [ ] Gider boşken maaş birimini değiştir → gider birimi maaşı takip eder (tek birim kullanan kişi için doğru varsayılan).
- [ ] "Başla" → Ana ekran: Kalan **8.680,20 ₺**, kur uyarısı **yok**.
  Ana ekrandaki Kalan = harcanabilir − Birikim zarfı (varsayılan %15): 10.212 × 0,85. Onboarding'deki 10.212 ile farkı bu; hata değil, birikim payı.
- [ ] Profil › Sabit giderler: "1.200 £ · 79.788 ₺" satırı var; düzenlemeye açınca birim £, tutar 1.200.

## 3. Borçlar (₺)

- [ ] Yeni borç: kredi kartı, Garanti, 25000 ₺, plan 5000 ₺, son ödeme 24. Faiz alanı ₺ seçilince 3,75 ile dolar; kullanıcı değiştirdiyse birim değişince üzerine yazılmaz.
- [ ] Yeni borç: kredi, 60000 ₺, taksit 4000 ₺, 15 taksit, gün 10.
- [ ] Borçlar sekmesi toplam 85.000 ₺; her kartta "Ay başı" girilen bakiyeyle aynı (ay ortasında eklense de).
- [ ] Borçlar sekmesi toplam 85.000 ₺. Ana ekran Kalan: (10.212 − 9.000) × 0,85 = **1.030,20 ₺** (harcanabilir 1.212 ₺, %15 birikim düşüldü).
- [ ] Ödemeler › kart planını "ödendi" işaretle → kart 20.000 ₺; geri al → 25.000 ₺ (gidip gelince erimez).
- [ ] Ödeme kaydet ekranı plan tutarıyla (5.000) açılır; hepsini silip yeniden yaz, önizleme "Kart borcu" her tuşta güncellenir. 75000 yazarsan kırmızı "Kayıtlı borçtan 50.000 ₺ fazla" uyarısı çıkar.
- [ ] Borçlar › Garanti › Ödeme kaydet 7500 → kart 17.500 ₺; "Bu ay ödenen" 7.500; harcanabilir 1.212 − 2.500 = **−1.288 ₺**, Ana ekran Kalan bunun %85'i, eksi gösterir (ödenen plandan büyükse ödenen düşer).
- [ ] Borcu düzenle: tutar alanında 17.500 görünür, bir rakam sil geri yaz, kaydet → değişmez.

## 4. Harcama (£)

- [ ] Ana ekran + → tuş takımı üstünde para birimi segmenti **var** (kur bilindiği için). £ seç.
- [ ] 4,50 yaz → altında "= 299,21 ₺". Kategori seç, kaydet.
- [ ] Listede satır: "−299,21 ₺" ve altında "£4,50". Fişteki tutar korunur.
- [ ] + tekrar → birim **£ hatırlanır**; ₺'ye geçmek tek dokunuş.
- [ ] 62 £ kaydet → 4.122,38 ₺. Harcanan toplam 4.421,59 ₺; Kalan buna göre düşer, eksiye geçince eksi gösterir, sıfırda durmaz.
- [ ] Hızlı şablon olarak kaydedip şablondan ekle → aynı ₺ tutar.
- [ ] Taksit 3 → üç eşit parça, toplam kuruşu kuruşuna aynı.

## 5. Ana para birimi değişimi

- [ ] Profil › Para birimi ve kur › £ seç › "Değiştir" → seçici hemen "£ İngiliz Sterlini" olur (önceden onay hiçbir şey yapmıyordu).
- [ ] Maaş satırı "90.000 ₺ · £1.353,59" (tutar değişmedi, birim etiketi ₺ kaldı).
- [ ] Sabit gider "£1.200" (artık ana birim). Borçlar "₺" etiketli, yanında ≈ £ karşılığı.
- [ ] Kur ekranı: "1 £ = 66,49 ₺" (internet kapalı olsa bile eldeki kurdan türetilir, boş kalmaz).
- [ ] Harcanabilir: 1.353,59 − 1.200 − 135,36 = **£18,23** (yuvarlama ±0,01); Ana ekran Kalan bunun %85'i.
- [ ] Geri ₺'ye dön → bütün sayılar bölüm 3'teki haline döner.

## 6. Kur yokken (uçak modu)

- [ ] Sıfırla, uçak modu, onboarding'de maaş ₺ + gider £ → "Kur alınamadı" uyarısı, harcanabilir **gösterilmez** (yanlış sayı yerine boş).
- [ ] Başla → Ana ekranda sarı kart: **"£ kuru yok"**. Profil satırında "Kur eksik: £" kırmızı.
- [ ] Harcama ekranında para birimi segmenti **yok** (kuru olmayan birimle giriş yapılamaz).
- [ ] Kur ekranından elle "1 £ = 66" yaz, kaydet → uyarı kalkar, harcanabilir 90.000 − 79.200 = 10.800 ₺ (Kalan bunun %85'i).
- [ ] İnterneti aç, "Şimdi güncelle" → gerçek kur gelir, elle girilen üzerine yazılır (otomatik açıkken); Kalan güncellenir.

## 7. Silme

- [ ] Ana ekranda harcamayı sola kaydır › Sil → listeden kalkar, Harcanan ve Kalan harcama kadar geri gelir.
- [ ] Borçlar › karta dokun › Sil › onayla → kart listeden kalkar; "Ay başından beri" hayalet eksi göstermez.
- [ ] Bakiyesi 0 olan kartı düzenle (ad ya da plan değiştir) → "Kaydet" açık; kredi/taksitte ise kalan borç 0 olamaz.
- [ ] Karta bağlı sabit gider (ör. Netflix "Garanti'den ödenir") varken kartı sil → gider Profil'de durur, "Hesaptan" olur, bütçeden düşmeye devam eder.
- [ ] Profil › sabit gideri düzenle › Sil → Kalan gider kadar artar.
- [ ] Profil › geliri sil → Kalan gelir kadar düşer, eksiyse "Aylık açık" görünür.
- [ ] Profil › Sıfırla › Hepsini sil → ilk açılış ekranı; uygulamayı kapat-aç, yine ilk açılış (dosya kalmadı). Widget da sıfırlanır.

## 8. Kalıcılık

- [ ] Uygulamayı kapat-aç: tüm tutarlar ve birim etiketleri aynı.
- [ ] Widget: Ana ekrandaki "bugün kalan" ile aynı sayı ve aynı sembol.
- [ ] Yedek al › Sıfırla › Yedekten dön → bölüm 3-4 sayıları aynı.

## Bilinen tasarım kararları (hata değil)

- Ana ekrandaki "Kalan", harcanabilirden Birikim zarfı payı (varsayılan %15) düşülmüş haldir. Profil › Zarflar'dan Birikim %0 yapılırsa ikisi eşitlenir.

- Kur güncellenince £ cinsinden sabit giderin ₺ karşılığı ve dolayısıyla "Kalan" değişir; harcamalar ise girildiği günün kuruyla sabitlenmiştir.
- Yuvarlama kuruş hassasiyetinde; ₺→£→₺ gidiş dönüşte en fazla 1 kuruş sapma normal.
