# Pocket açılış animasyonu

preview.html dosyasını tarayıcıda açın. İki tema birlikte oynar; Tekrar oynat düğmesi animasyonu yeniden başlatır.
pocket-launch-light.svg ve pocket-launch-dark.svg ayrı, bağımsız oynatılabilir vektör animasyonlarıdır.

Süre: 1,8 saniye. Bir kez oynar ve logo üzerinde durur.
0–1062 ms: para yukarıdan düşer ve cebin içinde tamamen kaybolur.
1062–1188 ms: para kısa süre tamamen içeride kalır.
1188–1674 ms: geri sekerek yarısı dışarıda kalacak konuma yerleşir.
990–1530 ms: cep darbe ile esner ve toparlanır.
1260–1800 ms: marka ve slogan belirir.
Hareketi azalt tercihi etkinse sabit son kare gösterilir.

Seçilen cep + P tasarımı animasyon için vektör olarak yeniden çizildi; PNG'nin birebir piksel kopyası değildir.
Web/SVG önizlemesidir. SwiftUI açılış akışına henüz bağlanmadı. iOS uygulamasına alınırken aynı hareket SwiftUI ile uygulanmalıdır.
