# Pocket logo görselleri

Seçilen yön: para taşıyan cep + P. Slogan: **What's in my Pocket**.

## Dosyalar

| Dosya | Kullanım |
|---|---|
| symbol-light.png | Açık zemin üzerinde şeffaf sembol; web, profil ve küçük marka alanları |
| logo-light.png | Şeffaf, sloganlı logo; karşılama ve tanıtım görsellerinde açık zeminde |
| logo-dark.png | Lacivert zeminli sloganlı logo; koyu tanıtım ve karşılama görselleri |
| icon-light.png | Açık kare ikon; ana ekran veya sosyal medya avatarı için kaynak |
| icon-dark.png | Koyu kare ikon; ana ekran veya sosyal medya avatarı için kaynak |
| approved-concept.png | Kullanıcının seçtiği ilk tasarım referansı |

## Kullanım

- Light dosyaları açık zemin, dark dosyaları koyu zemin içindir.
- Sembolü ve logoyu orantılı ölçekleyin; esnetmeyin.
- Sloganı yalnızca okunabilecek büyüklükte kullanın.
- Şeffaf açık logo için önerilen zemin #EEF1F6 veya #F7F7FA.
- Gece paleti #1A2140, #B4BE7A, #C9D49A, #EFE6D3.
- Açık palet #3B4A7A, #F1F6B8, #DDE6F0, #202124.

## Üretim ve durum

Yerleşik imagegen aracıyla PNG olarak üretildi. Bunlar raster görsellerdir; düzenlenebilir vektör ana dosyası değildir. Üretimde renk ve geometri küçük farklılıklar gösterebilir. Şeffaf koyu sürümlerde kenar artıkları görüldüğünden pakete alınmadı; koyu logo temiz lacivert zeminle sunuldu.

İkon kaynakları 1254×1254 pikseldir. App Store tesliminden önce 1024×1024 çıktı ve Xcode AppIcon bağlantısı hazırlanmalıdır. Mevcut Assets.xcassets/AppIcon değiştirilmedi. Bu klasör tasarım kaynaklarını tutar; uygulama davranışı değiştirilmedi.

Boyutlar manifest.json içinde, ilk üretim tarifleri generation-prompts.json içindedir. Koyu sloganlı logo son aşamada açık logonun geometrisini koruyarak lacivert zemin, adaçayı sembol ve krem yazıyla yeniden üretildi.
