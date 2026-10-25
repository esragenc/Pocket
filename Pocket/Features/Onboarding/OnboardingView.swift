import SwiftUI
import PocketCore

/// İlk açılış. İki yol: düzenli maaş (maaş günü + aylık gelir) ya da toplu birikim (tutar + kaç ay).
/// Her tutarın yanında para birimi seçilir; maaşın ya da birikimin birimi bütçenin ana birimi olur.
/// Hepsi Profil'den sonradan değişir.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState

    // NOT: `@State` view'a ait yerel durum; React'teki useState. Değer değişince sadece bu view
    // yeniden çizilir. Form taslağı burada tutulur, kaydedilince AppState'e gider.
    @State private var mode: IncomeMode = .salary
    @State private var salaryDay = 1
    @State private var baseCurrency = Currency.defaultCode()
    @State private var incomeText = ""
    @State private var fundText = ""
    @State private var fixedText = ""
    /// Sabit giderlerin birimi; ana birimden farklıysa kurla çevrilir.
    /// NOT: Önceden "nil = ana birim" diye tutuluyordu. Önce sterlinle gider girip sonra maaşı liraya
    /// çevirince gider de sessizce liraya dönüyordu (1.280 £ → 1.280 ₺). Artık birim açıkça saklanır.
    @State private var fixedCurrencyCode = Currency.defaultCode()
    @State private var planMode: PlanMode = .months
    @State private var months = 6
    @State private var spendingText = ""
    @State private var rates: [String: Decimal] = [:]
    @State private var isSaving = false
    @State private var isLoadingRates = false

    // NOT: Ekrana özgü küçük enum'lar view içinde tanımlanır; dışarıdan kimse kullanmaz, isim alanı kirlenmez.
    private enum IncomeMode: Hashable { case salary, savings }
    private enum PlanMode: Hashable { case months, spending }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                heading
                modeCard
                if mode == .salary {
                    salaryDayCard
                    incomeCard
                } else {
                    fundCard
                }
                fixedCard
                if mode == .savings { planCard }
                summaryCard
                startButton
            }
            .padding(Spacing.l)
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        // NOT: `.task(id:)` kimlik değişince önceki işi iptal edip yeniden başlatır; React'teki useEffect bağımlılığı gibi.
        // Kur sadece sabit giderler başka birimdeyse çekilir; aksi halde onboarding internete çıkmaz.
        .task(id: "\(baseCurrency)-\(fixedCurrency ?? "")") {
            guard fixedCurrency != nil else { return }
            isLoadingRates = true
            defer { isLoadingRates = false }
            let fetched = await appState.previewRates(base: baseCurrency)
            // İptal edilen eski istek boş sonuçla yenisinin kurlarını ezmesin.
            guard !Task.isCancelled else { return }
            rates = fetched
        }
        // Gider tutarı girilmemişken birimi maaşı takip eder; tutar girildiyse yanında görünen birim korunur.
        .onChange(of: baseCurrency) { _, newValue in
            if fixed.isZero { fixedCurrencyCode = newValue }
        }
    }

    // MARK: - Hesaplar

    private var income: Money? { MoneyParser.parse(incomeText) }
    private var fund: Money? { MoneyParser.parse(fundText) }
    private var fixed: Money { MoneyParser.parse(fixedText) ?? .zero }
    /// nil ise sabit giderler ana birimde; kayıtta da bu biçimde saklanır.
    private var fixedCurrency: String? { fixedCurrencyCode == baseCurrency ? nil : fixedCurrencyCode }
    private var converter: CurrencyConverter { CurrencyConverter(baseCode: baseCurrency, rates: rates) }
    private var fixedInBase: Money { converter.toBase(fixed, from: fixedCurrency) }
    private var isMissingRate: Bool { fixedCurrency != nil && !fixed.isZero && converter.rate(for: fixedCurrency ?? "") == nil }

    /// Birikim modunda seçilen plan: ay sayısından ya da aylık harcamadan.
    private var runwayPlan: RunwayPlan? {
        guard let fund else { return nil }
        switch planMode {
        case .months:
            return RunwayPlanner.plan(fund: fund, monthlyCommitments: fixedInBase, months: months)
        case .spending:
            guard let spending = MoneyParser.parse(spendingText),
                  let count = RunwayPlanner.months(fund: fund, monthlyCommitments: fixedInBase, monthlySpending: spending), count > 0
            else { return nil }
            return RunwayPlanner.plan(fund: fund, monthlyCommitments: fixedInBase, months: count)
        }
    }

    /// Kur gelmeden yabancı gider ana birimde sayılırdı (1.280 £ = 1.280 ₺); yanlış rakam yerine hiç gösterilmez.
    private var spendable: Money? {
        guard !isMissingRate else { return nil }
        return switch mode {
        case .salary: income.map { $0 - fixedInBase }
        case .savings: runwayPlan?.monthlySpendable
        }
    }

    private var canContinue: Bool {
        guard !isSaving else { return false }
        switch mode {
        case .salary: return (income?.kurus ?? 0) > 0
        case .savings: return (fund?.kurus ?? 0) > 0 && runwayPlan != nil
        }
    }

    // MARK: - Parçalar

    private var heading: some View {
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
    }

    private var modeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Paran nasıl geliyor?").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Picker("Gelir türü", selection: $mode.animation(.snappy)) {
                    Text("Düzenli maaş").tag(IncomeMode.salary)
                    Text("Birikimle idare").tag(IncomeMode.savings)
                }
                .pickerStyle(.segmented)
                Text(mode == .salary
                     ? "Her ay maaş yatıyor; bütçe maaş gününden maaş gününe kurulur."
                     : "Maaş yok, elinde toplu para var; onu aylara bölüp plan yaparız.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var salaryDayCard: some View {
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
    }

    private var incomeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Aylık gelirin").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                CurrencyPicker(selection: $baseCurrency)
                MoneyField(text: $incomeText, placeholder: baseCurrency == "TRY" ? "60.000" : "3.000", symbol: Currency.symbol(for: baseCurrency))
                Text("Maaşın para birimi bütçenin ana birimi olur. Başka birimdeki gelir, gider ve borçları sonra kurla ekleyebilirsin.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var fundCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Elindeki toplam birikim").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                CurrencyPicker(selection: $baseCurrency)
                MoneyField(text: $fundText, placeholder: baseCurrency == "TRY" ? "300.000" : "12.000", symbol: Currency.symbol(for: baseCurrency))
                Text("Birikimin para birimi bütçenin ana birimi olur. Bütçe ayı ayın 1'inde başlar; Profil'den değişir.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var fixedCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Aylık sabit giderler ve borç ödemeleri").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text("Kira, faturalar, abonelikler, taksitler. Şimdilik tek toplam; sonra kalem kalem gireceğiz.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                CurrencyPicker(selection: $fixedCurrencyCode)
                MoneyField(text: $fixedText, placeholder: "0", symbol: Currency.symbol(for: fixedCurrencyCode))
                if fixedCurrency != nil {
                    Text(isLoadingRates && isMissingRate
                         ? "Kur alınıyor…"
                         : isMissingRate
                         ? "Kur alınamadı; giderler ana birime açılışta çevrilecek."
                         : "\(rateLabel) · \(fixedInBase.formatted(currencyCode: baseCurrency))")
                        .font(Typography.caption).foregroundStyle(isMissingRate && !isLoadingRates ? Theme.danger : Theme.textSecondary)
                }
            }
        }
    }

    private var planCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Plan").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Picker("Plan türü", selection: $planMode.animation(.snappy)) {
                    Text("Kaç ay sürsün").tag(PlanMode.months)
                    Text("Ayda ne harcarım").tag(PlanMode.spending)
                }
                .pickerStyle(.segmented)
                if planMode == .months {
                    Stepper(value: $months, in: 1...120) {
                        Text("\(months) ay").font(Typography.title).monospacedDigit().foregroundStyle(Theme.textPrimary)
                    }
                } else {
                    MoneyField(text: $spendingText, placeholder: "0", symbol: Currency.symbol(for: baseCurrency))
                }
                Text(planHint).font(Typography.caption).foregroundStyle(runwayPlan?.isFeasible == false ? Theme.danger : Theme.textSecondary)
            }
        }
    }

    private var planHint: String {
        guard let fund else { return String(localized: "Önce birikimini gir.") }
        switch planMode {
        case .months:
            guard let plan = runwayPlan, plan.isFeasible else {
                return String(localized: "Bu sürede sabit giderler bile karşılanmıyor. Ay sayısını azalt.")
            }
            if let maximum = RunwayPlanner.maximumMonths(fund: fund, monthlyCommitments: fixedInBase) {
                return String(localized: "Hiç ek harcama yapmazsan en fazla \(maximum) ay.")
            }
            return String(localized: "Birikim her ay eşit paylara bölünür.")
        case .spending:
            guard MoneyParser.parse(spendingText) != nil else { return String(localized: "Zorunlu ödemeler dışında ayda ne kadar harcayacağını yaz.") }
            guard let plan = runwayPlan else { return String(localized: "Birikim bu harcamayla bir ayı bile çıkarmıyor.") }
            return String(localized: "\(plan.months) ay yeter · \(endLabel(afterMonths: plan.months))")
        }
    }

    @ViewBuilder
    private var summaryCard: some View {
        if let spendable {
            Card {
                HStack {
                    Text("Aylık harcanabilir").font(Typography.headline).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    AmountText(amount: spendable, currencyCode: baseCurrency, font: Typography.title, color: spendable.isNegative ? Theme.danger : Theme.accentDeep)
                }
            }
        }
    }

    private var startButton: some View {
        Button {
            save()
        } label: {
            Text("Başla")
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canContinue)
        .opacity(canContinue ? 1 : 0.5)
    }

    /// "1 £ = 66,49 ₺". Önceden hep "1 ₺ = 0,02 £" yazıyordu; iki haneye yuvarlanan kur hesabı yanlış gösteriyordu.
    private var rateLabel: String {
        guard let code = fixedCurrency, let rate = converter.readableRate(for: code) else { return "" }
        return RateFormatting.label(rate)
    }

    private func endLabel(afterMonths count: Int) -> String {
        let end = Calendar.current.date(byAdding: .month, value: count, to: .now) ?? .now
        return end.formatted(.dateTime.month(.wide).year())
    }

    // MARK: - Kayıt

    /// İlk açılıştaki tek toplam, gerçek bir sabit gider kalemi olarak kaydedilir; Profil'den düzenlenir, bölünür, silinir.
    /// NOT: Önceden profilde "kaba tahmin" alanı olarak saklanıyordu; listede görünmediği için düzenlenemiyordu.
    private var fixedExpenseItems: [FixedExpense] {
        guard fixed.kurus > 0 else { return [] }
        return [FixedExpense(name: String(localized: "Sabit giderler"), amount: fixed, dueDay: mode == .salary ? salaryDay : 1, currencyCode: fixedCurrency)]
    }

    private func save() {
        isSaving = true
        let profile: Profile
        switch mode {
        case .salary:
            guard let income else { return }
            profile = Profile(
                salaryDay: salaryDay,
                incomes: [IncomeSource(name: String(localized: "Maaş"), amount: income)],
                fixedExpenses: fixedExpenseItems,
                currencyCode: baseCurrency,
                exchangeRates: rates,
                ratesUpdatedAt: rates.isEmpty ? nil : .now
            )
        case .savings:
            guard let fund, let plan = runwayPlan else { return }
            let startCycle = SalaryCycle(salaryDay: 1).cycle(containing: .now)
            profile = Profile(
                salaryDay: 1,
                incomes: [],
                fixedExpenses: fixedExpenseItems,
                savingsFund: SavingsFund(total: fund, startCycleID: startCycle.id, plannedMonths: plan.months),
                currencyCode: baseCurrency,
                exchangeRates: rates,
                ratesUpdatedAt: rates.isEmpty ? nil : .now
            )
        }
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
        // NOT: Her tuşta metin yeniden biçimlenir ("12000" → "12.000"). Biçimli metin tekrar biçimlenince
        // değişmediği için onChange ikinci kez tetiklenmez; döngü yok. İmleç sona gider, sayı girişinde sorun değil.
        .onChange(of: text) { _, newValue in
            let formatted = MoneyInputFormatter.format(newValue)
            if formatted != newValue { text = formatted }
        }
    }
}

#Preview {
    OnboardingView()
        .environment(PreviewData.emptyState())
}
