import SwiftUI
import PocketCore

/// Ana para birimi ve kurlar. Kur "1 ana birim = X yabancı" olarak girilir, örn. 1 £ = 55 ₺.
///
/// NOT: Kur elle girilir; uygulama internete çıkmaz. Ana birim değişince eski kurlar anlamsızlaşır,
/// bu yüzden sıfırlanır ve kullanıcıya söylenir.
struct CurrencySettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var rateTexts: [String: String] = [:]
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
                    HStack {
                        Text("1 \(Currency.symbol(for: base)) =").foregroundStyle(Theme.textSecondary)
                        TextField("0", text: Binding(
                            get: { rateTexts[code] ?? "" },
                            set: { rateTexts[code] = $0 }
                        ))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .onSubmit { save(code) }
                        Text(Currency.symbol(for: code)).foregroundStyle(Theme.textSecondary)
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
        .confirmationDialog("Ana para birimi değişsin mi?", isPresented: Binding(get: { confirmBaseChange != nil }, set: { if !$0 { confirmBaseChange = nil } }), titleVisibility: .visible) {
            Button("Değiştir") {
                guard let code = confirmBaseChange else { return }
                Task { await appState.setBaseCurrency(code) }
                rateTexts = [:]
                confirmBaseChange = nil
            }
        } message: {
            Text("Gelir, gider, borç ve birikim kayıtları kendi para biriminde kalır; yeni ana birime kurla çevrilir. Bu ayın harcamaları ise eski birimde girildi, yeni birime etiketlenir.")
        }
    }

    private func loadRateTexts() {
        for code in foreign {
            if let rate = appState.profile?.exchangeRates[code] {
                rateTexts[code] = rate.formatted(.number.locale(Locale(identifier: "tr_TR")).grouping(.never).precision(.fractionLength(0...4)))
            }
        }
    }

    private func save(_ code: String) {
        let text = (rateTexts[code] ?? "").replacingOccurrences(of: ",", with: ".")
        let rate = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
        Task { await appState.setExchangeRate(code, rate: rate) }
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
