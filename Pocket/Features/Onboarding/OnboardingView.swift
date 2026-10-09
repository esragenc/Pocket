import SwiftUI
import PocketCore

/// İlk açılış: maaş günü, gelir, sabit gider toplamı. Hepsi Profil'den sonradan değişir.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState

    // NOT: `@State` view'a ait yerel durum; React'teki useState. Değer değişince sadece bu view
    // yeniden çizilir. Form taslağı burada tutulur, kaydedilince AppState'e gider.
    @State private var salaryDay = 1
    @State private var currencyCode = Currency.defaultCode()
    @State private var incomeText = ""
    @State private var fixedText = ""
    @State private var isSaving = false

    private var income: Money? { MoneyParser.parse(incomeText) }
    private var fixed: Money { MoneyParser.parse(fixedText) ?? .zero }
    private var canContinue: Bool { (income?.kurus ?? 0) > 0 && !isSaving }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    // NOT: `.textCase(.uppercase)` yerel kurala uyar; Türkçe'de "i" → "İ" olur. Slogan İngilizce,
                    // o yüzden büyük harfi metnin kendisine yazdık.
                    Text("WHAT'S IN MY POCKET")
                        .font(Typography.label)
                        .foregroundStyle(Theme.accentDeep)
                    Text("Üç soru, sonra hazırsın")
                        .font(Typography.title)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Hepsini sonradan Profil'den değiştirebilirsin.")
                        .font(Typography.callout)
                        .foregroundStyle(Theme.textSecondary)
                }

                Card {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Para birimin").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        CurrencyPicker(selection: $currencyCode)
                        Text("Bütçe bu para biriminde tutulur. Başka para birimindeki hesapları sonra kurla ekleyebilirsin.")
                            .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Maaş günün ayın kaçı?").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        Picker("Maaş günü", selection: $salaryDay) {
                            ForEach(1...31, id: \.self) { day in
                                Text("\(day)").tag(day)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 110)
                        Text("Bütçe döngün bu günde başlar, ayın 1'inde değil.")
                            .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Aylık gelirin").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        MoneyField(text: $incomeText, placeholder: currencyCode == "TRY" ? "60.000" : "3.000", symbol: Currency.symbol(for: currencyCode))
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Sabit giderlerin toplamı").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        Text("Kira, faturalar, abonelikler. Şimdilik tek toplam; sonra kalem kalem gireceğiz.")
                            .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                        MoneyField(text: $fixedText, placeholder: "0", symbol: Currency.symbol(for: currencyCode))
                    }
                }

                if let income {
                    Card {
                        HStack {
                            Text("Harcanabilir").font(Typography.headline).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            AmountText(amount: income - fixed, currencyCode: currencyCode, font: Typography.title, color: Theme.accentDeep)
                        }
                    }
                }

                Button {
                    save()
                } label: {
                    Text("Başla")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canContinue)
                .opacity(canContinue ? 1 : 0.5)
            }
            .padding(Spacing.l)
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
    }

    private func save() {
        guard let income else { return }
        isSaving = true
        var profile = Profile(salaryDay: salaryDay, monthlyIncome: income, fixedExpensesTotal: fixed)
        profile.currencyCode = currencyCode
        // NOT: `Task { }` senkron bir yerden (buton tıklaması) async fonksiyon çağırmanın yolu.
        Task { await appState.completeOnboarding(with: profile) }
    }
}

/// Para girişi alanı: sayısal klavye, sağda para birimi.
struct MoneyField: View {
    @Binding var text: String
    var placeholder: String
    var symbol: String = "₺"

    // NOT: `@Binding` ebeveynin @State'ine çift yönlü bağ; değeri değiştirince ebeveyn de güncellenir.
    // React'te value + onChange çiftini tek parametrede taşımak gibi.

    var body: some View {
        HStack {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .font(Typography.title)
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
            Text(symbol).font(Typography.title).foregroundStyle(Theme.textSecondary)
        }
        .padding(Spacing.m)
        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
    }
}

#Preview {
    OnboardingView()
        .environment(PreviewData.emptyState())
}
