import SwiftUI
import PocketCore

/// Ana para birimi ve kurlar. Kur okunur yönde gösterilip girilir: 1 £ = 66,49 ₺ (ana birim lira olsa da).
///
/// NOT: Kurlar Frankfurter'dan gelir, elle de düzeltilebilir. Ana birim değişince kurlar yeni birime göre
/// yeniden çekilir ve kullanıcıya söylenir.
struct CurrencySettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var rateTexts: [String: String] = [:]
    /// Her satırın yönü ("1 £ = X ₺" mı "1 £ = X $" mı) ve yüklendiği andaki metni.
    /// NOT: Yalnızca metni değişen kur kaydedilir. Önceden "kaydet" ekranda yuvarlanmış kuru (0,0150)
    /// geri yazıyor, internetten gelen 0,01504'ü bozuyordu; 1.280 £ yaklaşık 200 ₺ fazla çıkıyordu.
    @State private var directions: [String: ReadableRate] = [:]
    @State private var loadedTexts: [String: String] = [:]
    @State private var confirmBaseChange: String?

    private var base: String { appState.currencyCode }
    private var foreign: [String] { Currency.supported.filter { $0 != base } }

    var body: some View {
        Form {
            Section {
                Picker("Ana para birimi", selection: Binding(
                    get: { base },
                    set: { code in if code != base { confirmBaseChange = code } }
                )) {
                    ForEach(Currency.supported, id: \.self) { code in
                        Text("\(Currency.symbol(for: code)) \(Currency.name(for: code))").tag(code)
                    }
                }
            } footer: {
                Text("Bütçe, zarflar ve raporlar bu para biriminde hesaplanır. Diğer para birimindeki gelir, gider ve borçlar kurla çevrilir.")
            }
            Section {
                Toggle("Kurları otomatik güncelle", isOn: Binding(
                    get: { appState.profile?.autoUpdateRates ?? true },
                    set: { enabled in Task { await appState.setAutoUpdateRates(enabled) } }
                ))
                Button {
                    Task { await appState.refreshExchangeRates(); loadRateTexts() }
                } label: {
                    HStack {
                        Label("Şimdi güncelle", systemImage: "arrow.clockwise")
                        Spacer()
                        if appState.isRefreshingRates { ProgressView() }
                    }
                }
            } header: {
                Text("Otomatik kur")
            } footer: {
                if let error = appState.ratesError {
                    Text("Kur alınamadı: \(error). Eski kurlar kullanılıyor.")
                } else if let updated = appState.profile?.ratesUpdatedAt {
                    Text("Kaynak: Avrupa Merkez Bankası (Frankfurter), iş günlerinde günde bir. Son güncelleme \(updated.formatted(.dateTime.day().month().hour().minute())).")
                } else {
                    Text("Kaynak: Avrupa Merkez Bankası (Frankfurter), iş günlerinde günde bir. Henüz çekilmedi.")
                }
            }
            Section {
                ForEach(foreign, id: \.self) { code in
                    let direction = direction(for: code)
                    HStack {
                        Text("1 \(Currency.symbol(for: direction.unitCode)) =").foregroundStyle(Theme.textSecondary)
                        TextField("0", text: Binding(
                            get: { rateTexts[code] ?? "" },
                            set: { rateTexts[code] = $0 }
                        ))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .onSubmit { save(code) }
                        Text(Currency.symbol(for: direction.quoteCode)).foregroundStyle(Theme.textSecondary)
                    }
                }
            } header: {
                Text("Kurlar")
            } footer: {
                Text("Otomatik güncelleme açıkken buradaki değerler bir sonraki çekime kadar geçerli. Bankanın kuru farklıysa kapatıp elle gir.")
            }
            Section {
                Button("Elle girilen kurları kaydet") { foreign.forEach(save) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .themedFormRows()
        .navigationTitle("Para birimi ve kur")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadRateTexts() }
        .onChange(of: appState.profile?.ratesUpdatedAt) { _, _ in loadRateTexts() }
        // NOT: `presenting:` seçilen kodu butona parametre olarak verir. Önceden `confirmBaseChange` state'inden
        // okunuyordu; SwiftUI diyaloğu kapatırken önce o state'i nil yapıyor, buton kodu sonra çalışıyor ve
        // `guard let` boş bulup çıkıyordu. "Değiştir"e basınca hiçbir şey olmuyordu.
        .confirmationDialog("Ana para birimi değişsin mi?", isPresented: Binding(get: { confirmBaseChange != nil }, set: { if !$0 { confirmBaseChange = nil } }), titleVisibility: .visible, presenting: confirmBaseChange) { code in
            Button("Değiştir") {
                Task { await appState.setBaseCurrency(code) }
                rateTexts = [:]
                directions = [:]
                loadedTexts = [:]
            }
        } message: { _ in
            Text("Gelir, gider, borç ve birikim kayıtları kendi para biriminde kalır; yeni ana birime kurla çevrilir. Bu ayın harcamaları ise eski birimde girildi, yeni birime etiketlenir.")
        }
    }

    private func direction(for code: String) -> ReadableRate {
        directions[code] ?? ReadableRate(unitCode: base, quoteCode: code, value: 0)
    }

    private func loadRateTexts() {
        for code in foreign {
            guard let rate = appState.converter.readableRate(for: code) else { continue }
            let text = RateFormatting.value(rate.value)
            directions[code] = rate
            rateTexts[code] = text
            loadedTexts[code] = text
        }
    }

    private func save(_ code: String) {
        let text = rateTexts[code] ?? ""
        guard text != (loadedTexts[code] ?? "") else { return }
        var rate = direction(for: code)
        rate.value = Decimal(string: text.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")) ?? 0
        loadedTexts[code] = text
        Task { await appState.setExchangeRate(code, rate: rate.storedRate(baseCode: base)) }
    }
}

/// Para birimi seçimi için küçük segment; formlarda ve harcama girişinde kullanılır.
struct CurrencyPicker: View {
    @Binding var selection: String
    var codes: [String] = Currency.supported

    var body: some View {
        Picker("Para birimi", selection: $selection) {
            ForEach(codes, id: \.self) { code in
                Text(Currency.symbol(for: code)).tag(code)
            }
        }
        .pickerStyle(.segmented)
    }
}

extension Money {
    /// Yabancı tutarı kendi birimiyle ve ana birim karşılığıyla yazar: "500 ₺ · £9,09". Ana birimdeyse tek değer.
    func formattedWithBase(code: String?, converter: CurrencyConverter) -> String {
        guard let code, code != converter.baseCode else { return formatted(currencyCode: converter.baseCode) }
        let own = formatted(currencyCode: code)
        guard converter.rate(for: code) != nil else { return own }
        return "\(own) · \(converter.toBase(self, from: code).formatted(currencyCode: converter.baseCode))"
    }
}

#Preview {
    NavigationStack { CurrencySettingsView() }.environment(PreviewData.populatedState())
}
