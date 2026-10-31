import Foundation

/// Kullanıcı ayarları ve sabit mali tablo: gelirler, sabit giderler, maaş günü.
/// İlk açılışta doldurulur, Profil ekranından değişir. Dosya: `profile.json`.
public struct Profile: Hashable, Codable, Sendable {
    /// JSON şeması değişirse eski dosyaları dönüştürmek için.
    public var schemaVersion: Int
    /// Ayın kaçında maaş yatıyor (1...31). Döngü bu günde başlar.
    public var salaryDay: Int
    public var incomes: [IncomeSource]
    public var fixedExpenses: [FixedExpense]
    /// Kalem kalem gider girilmediyse kullanılan kaba toplam (ilk açılıştan gelir).
    public var fixedExpensesEstimate: Money
    /// Kaba toplamın para birimi; nil ise ana birim. Maaş sterlin, giderler lira olabilir.
    public var fixedExpensesEstimateCurrency: String?
    /// Toplu birikimle idare planı; maaşı olmayan ya da birikimden de harcayan kullanıcı için.
    public var savingsFund: SavingsFund?
    /// ISO 4217 kodu, örn. "TRY".
    public var currencyCode: String
    public var notificationsEnabled: Bool
    /// Her yeni döngünün planı bu şablondan kopyalanır.
    public var envelopeTemplate: [Envelope]
    public var debts: [Debt]
    public var payoffStrategy: PayoffStrategy
    /// "1 ana birim = X yabancı"; örn. GBP ana iken ["TRY": 55].
    public var exchangeRates: [String: Decimal]
    /// Kurların en son internetten çekildiği an; nil ise hiç çekilmedi ya da elle girildi.
    public var ratesUpdatedAt: Date?
    /// Kurlar otomatik güncellensin mi (varsayılan evet).
    public var autoUpdateRates: Bool
    /// Artı hesap (kredili mevduat) limiti; projeksiyonda eksiye bu kadar inmek "sarı", aşmak "kırmızı".
    public var overdraftLimit: Money
    /// Zor aylarda bile yapılacak asgari harcama (market, ulaşım). Harcanabilir bunun altına düşerse
    /// bütçe bu tabanı kullanır ve aradaki fark "borçlanma" olarak gösterilir. Sıfır ise taban yok.
    public var minimumMonthlySpending: Money

    public init(
        schemaVersion: Int = 2,
        salaryDay: Int,
        incomes: [IncomeSource],
        fixedExpenses: [FixedExpense] = [],
        fixedExpensesEstimate: Money = .zero,
        fixedExpensesEstimateCurrency: String? = nil,
        savingsFund: SavingsFund? = nil,
        currencyCode: String = "TRY",
        notificationsEnabled: Bool = false,
        envelopeTemplate: [Envelope] = Envelope.defaultTemplate,
        debts: [Debt] = [],
        payoffStrategy: PayoffStrategy = .avalanche,
        exchangeRates: [String: Decimal] = [:],
        ratesUpdatedAt: Date? = nil,
        autoUpdateRates: Bool = true,
        overdraftLimit: Money = .zero,
        minimumMonthlySpending: Money = .zero
    ) {
        self.schemaVersion = schemaVersion
        self.salaryDay = min(max(salaryDay, 1), 31)
        self.incomes = incomes
        self.fixedExpenses = fixedExpenses
        self.fixedExpensesEstimate = fixedExpensesEstimate
        self.fixedExpensesEstimateCurrency = fixedExpensesEstimateCurrency
        self.savingsFund = savingsFund
        self.currencyCode = currencyCode
        self.notificationsEnabled = notificationsEnabled
        self.envelopeTemplate = envelopeTemplate
        self.debts = debts
        self.payoffStrategy = payoffStrategy
        self.exchangeRates = exchangeRates
        self.ratesUpdatedAt = ratesUpdatedAt
        self.autoUpdateRates = autoUpdateRates
        self.overdraftLimit = overdraftLimit
        self.minimumMonthlySpending = minimumMonthlySpending
    }

    /// Ana para birimini değiştirir; her kayıt kendi biriminde kalır. nil ("ana birimdeki") kayıtlar önce eski
    /// birime sabitlenir, sonra yeni ana birime eşit olanlar yine nil'e sadeleşir. Kurlar sıfırlanır, yeniden çekilir.
    ///
    /// NOT: nil = "ana birim" kısayolu ucuzdur ama ana birim değişince anlamı kayar; bu fonksiyon o kaymayı önler.
    public func changingBaseCurrency(to newCode: String) -> Profile {
        var copy = self
        let oldCode = currencyCode
        func pinned(_ code: String?) -> String? {
            let resolved = code ?? oldCode
            return resolved == newCode ? nil : resolved
        }
        copy.incomes = incomes.map { var item = $0; item.currencyCode = pinned(item.currencyCode); return item }
        copy.fixedExpenses = fixedExpenses.map { var item = $0; item.currencyCode = pinned(item.currencyCode); return item }
        copy.debts = debts.map { var item = $0; item.currencyCode = pinned(item.currencyCode); return item }
        copy.fixedExpensesEstimateCurrency = fixedExpensesEstimate.isZero ? nil : pinned(fixedExpensesEstimateCurrency)
        if var fund = savingsFund { fund.currencyCode = pinned(fund.currencyCode); copy.savingsFund = fund }
        copy.currencyCode = newCode
        copy.exchangeRates = Self.rebasedRates(exchangeRates, from: oldCode, to: newCode)
        copy.ratesUpdatedAt = nil
        return copy
    }

    /// Kur tablosunu yeni ana birime göre yeniden türetir: 1 yeni = (1 eski = X yeni) ise eski için 1/X,
    /// diğer birimler için X_diğer / X_yeni. Yeni birimin kuru eski tabloda yoksa tablo boşalır.
    ///
    /// NOT: Önceden tablo siliniyordu; internet yoksa kur gelene kadar 1.200 £ bütçeye 1.200 ₺ olarak
    /// düşüyordu. Elimizdeki kurlardan türetmek, taze kur gelene kadar doğru sayıyı korur.
    static func rebasedRates(_ rates: [String: Decimal], from oldCode: String, to newCode: String) -> [String: Decimal] {
        guard oldCode != newCode else { return rates }
        guard let pivot = rates[newCode], pivot > 0 else { return [:] }
        var result: [String: Decimal] = [oldCode: 1 / pivot]
        for (code, rate) in rates where code != newCode && rate > 0 {
            result[code] = rate / pivot
        }
        return result
    }

    /// Kaydı olup kuru olmayan yabancı para birimleri. Boş değilse bütçe bu kalemleri 1:1 sayıyor demektir;
    /// arayüz uyarı gösterir.
    public var missingRateCurrencies: [String] {
        let codes = incomes.map(\.currencyCode) + fixedExpenses.map(\.currencyCode) + debts.map(\.currencyCode)
            + [fixedExpensesEstimateCurrency, savingsFund?.currencyCode]
        let foreign = Set(codes.compactMap { $0 }).subtracting([currencyCode])
        return foreign.filter { (exchangeRates[$0] ?? 0) <= 0 }.sorted()
    }

    public var hasAllRates: Bool { missingRateCurrencies.isEmpty }

    /// Bu döngüde geçerli gelir ve giderlerle sınırlı kopya. Ekranlar ve bütçe motoru bu kopya üzerinden
    /// çalışır; böylece "okul Şubat'a kadar" gibi süreli kayıtlar doğru ayda düşer.
    ///
    /// NOT: Profile bir struct; kopyalayıp filtrelemek ucuz ve orijinali değiştirmez.
    /// Tüm hesap property'leri değişmeden kalır, sadece girdi daralır.
    public func active(in cycleID: String, calendar: Calendar = .current) -> Profile {
        var copy = self
        copy.incomes = incomes.filter { $0.period.contains(cycleID) }
        copy.fixedExpenses = fixedExpenses.filter { $0.period.contains(cycleID) }
        let salary = SalaryCycle(salaryDay: salaryDay, calendar: calendar)
        copy.debts = debts.map { debt in
            var copy = debt
            copy.paidThisCycle = debt.payments.filter { salary.cycle(containing: $0.date).id == cycleID }.map(\.amount).sum()
            return copy
        }
        return copy
    }

    /// Borcu siler. Karta bağlı sabit giderlerin bağı kopar, hesaptan ödenir sayılır.
    ///
    /// NOT: Önceden yalnızca borç siliniyordu; karta bağlı Netflix gibi giderler ne kartın içinde ne de
    /// hesapta sayılıyor, bütçeden sessizce kayboluyordu.
    public mutating func removeDebt(id: Debt.ID) {
        debts.removeAll { $0.id == id }
        for index in fixedExpenses.indices where fixedExpenses[index].chargedToDebtID == id {
            fixedExpenses[index].chargedToDebtID = nil
        }
    }

    /// Yabancı para birimi kullanılan bir kayıt var mı; yoksa kur çekmeye gerek yok.
    public var usesForeignCurrency: Bool {
        let codes = incomes.map(\.currencyCode) + fixedExpenses.map(\.currencyCode) + debts.map(\.currencyCode)
            + [fixedExpensesEstimateCurrency, savingsFund?.currencyCode]
        return codes.contains { $0 != nil && $0 != currencyCode }
    }

    /// Düzenli bir gelir kaynağı var mı; yoksa bütçe tamamen birikimden yürür.
    public var hasRegularIncome: Bool { !incomes.isEmpty }

    public var converter: CurrencyConverter {
        CurrencyConverter(baseCode: currencyCode, rates: exchangeRates)
    }

    /// İlk açılış kısayolu: tek gelir "Maaş", kaba sabit gider toplamı.
    public init(salaryDay: Int, monthlyIncome: Money, fixedExpensesTotal: Money = .zero) {
        self.init(
            salaryDay: salaryDay,
            incomes: [IncomeSource(name: "Maaş", amount: monthlyIncome)],
            fixedExpensesEstimate: fixedExpensesTotal
        )
    }

    /// Ana para biriminde aylık gelir: gelir kaynakları + birikimden aylık pay; yabancı olanlar kurla çevrilir.
    public var monthlyIncome: Money {
        monthlyIncomeFromSources + savingsMonthlyDraw
    }

    /// Sadece gelir kaynakları (maaş + ek), birikim payı hariç; nakit projeksiyonu bunu kullanır.
    public var monthlyIncomeFromSources: Money {
        let converter = converter
        return incomes.map { converter.toBase($0.amount, from: $0.currencyCode) }.sum()
    }

    /// Birikim planının bu aya düşen payı, ana birimde. Plan yoksa sıfır.
    public var savingsMonthlyDraw: Money {
        guard let savingsFund else { return .zero }
        return converter.toBase(savingsFund.monthlyDraw, from: savingsFund.currencyCode)
    }

    /// Kalem kalem giderler varsa onların aylık karşılığı (ana birimde), yoksa kaba tahmin.
    /// Karta bağlı giderler burada sayılmaz; kart ödemesinin içinde düşerler.
    public var fixedExpensesTotal: Money {
        let active = fixedExpenses.filter(\.isActive)
        let converter = converter
        guard !active.isEmpty else { return converter.toBase(fixedExpensesEstimate, from: fixedExpensesEstimateCurrency) }
        return active.filter { $0.chargedToDebtID == nil }.map { converter.toBase($0.monthlyEquivalent, from: $0.currencyCode) }.sum()
    }

    /// Hesaptan ödenen sabit giderler; ödeme takviminde tek tek görünenler.
    public var unlinkedFixedExpenses: [FixedExpense] {
        fixedExpenses.filter { $0.chargedToDebtID == nil }
    }

    /// Bir karta bağlı aktif sabit giderler.
    public func fixedExpenses(chargedTo debtID: Debt.ID) -> [FixedExpense] {
        fixedExpenses.filter { $0.isActive && $0.chargedToDebtID == debtID }
    }

    /// Karta bağlı giderlerin aylık toplamı, kartın kendi para biriminde.
    public func recurringCharges(for debt: Debt) -> Money {
        let converter = converter
        let inBase = fixedExpenses(chargedTo: debt.id).map { converter.toBase($0.monthlyEquivalent, from: $0.currencyCode) }.sum()
        return converter.fromBase(inBase, to: debt.currencyCode ?? currencyCode)
    }

    /// Borçlar, karta bağlı giderler işlenmiş halde. Ödeme, takvim ve projeksiyon bunu kullanır.
    public var debtsForBudget: [Debt] {
        debts.map { debt in
            var copy = debt
            copy.recurringCharges = debt.kind == .creditCard ? recurringCharges(for: debt) : .zero
            return copy
        }
    }

    /// Bu ay bütçeden düşen borç ödemeleri (ödenen ya da plan), ana birimde.
    public var debtPaymentsTotal: Money {
        let converter = converter
        return debtsForBudget.filter(\.isActive).map { converter.toBase($0.budgetDeduction, from: $0.currencyCode) }.sum()
    }

    /// Bu döngüde borçlara ödenen toplam, ana birimde. `active(in:)` ile doldurulmuş profilde anlamlı.
    public var debtPaidThisCycle: Money {
        let converter = converter
        return debts.map { converter.toBase($0.paidThisCycle, from: $0.currencyCode) }.sum()
    }

    /// Sabit giderler ve borç ödemeleri çıkınca harcanabilir tutar. Negatifse "kırmızı mod".
    public var availableForSpending: Money {
        monthlyIncome - fixedExpensesTotal - debtPaymentsTotal
    }

    public var activeDebts: [Debt] {
        debts.filter { $0.isActive && !$0.remaining.isZero }
    }

    /// Borçlar sekmesinde listelenecekler: bakiyesi olanlar + bakiyesi sıfır olsa da kredi kartları
    /// (karta bağlı gider ve harcama taşıyabilirler).
    public var listedDebts: [Debt] {
        debtsForBudget.filter { $0.isActive && (!$0.remaining.isZero || $0.kind == .creditCard) }
    }

    public var subscriptions: [FixedExpense] {
        fixedExpenses.filter { $0.isActive && $0.isSubscription }
    }

    public var subscriptionsYearlyTotal: Money {
        let converter = converter
        return subscriptions.map { converter.toBase($0.yearlyTotal, from: $0.currencyCode) }.sum()
    }

    /// Aktif borçların toplamı, ana birimde.
    public var totalDebtInBase: Money {
        let converter = converter
        return activeDebts.map { converter.toBase($0.remaining, from: $0.currencyCode) }.sum()
    }
}

// NOT: Eski dosyalarda (schemaVersion 1) `monthlyIncome` ve `fixedExpensesTotal` düz alanlardı.
// Özel `init(from:)` o biçimi de okur; böylece sürüm atlayınca veri kaybolmaz. Encodable tarafı otomatik kalır.
extension Profile {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, salaryDay, incomes, fixedExpenses, fixedExpensesEstimate, fixedExpensesEstimateCurrency, savingsFund, currencyCode, notificationsEnabled, envelopeTemplate, debts, payoffStrategy, exchangeRates, ratesUpdatedAt, autoUpdateRates, overdraftLimit, minimumMonthlySpending
        case legacyMonthlyIncome = "monthlyIncome"
        case legacyFixedTotal = "fixedExpensesTotal"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let salaryDay = try container.decode(Int.self, forKey: .salaryDay)
        let currency = try container.decodeIfPresent(String.self, forKey: .currencyCode) ?? "TRY"
        let notifications = try container.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? false
        if let incomes = try container.decodeIfPresent([IncomeSource].self, forKey: .incomes) {
            self.init(
                schemaVersion: 2,
                salaryDay: salaryDay,
                incomes: incomes,
                fixedExpenses: try container.decodeIfPresent([FixedExpense].self, forKey: .fixedExpenses) ?? [],
                fixedExpensesEstimate: try container.decodeIfPresent(Money.self, forKey: .fixedExpensesEstimate) ?? .zero,
                fixedExpensesEstimateCurrency: try container.decodeIfPresent(String.self, forKey: .fixedExpensesEstimateCurrency),
                savingsFund: try container.decodeIfPresent(SavingsFund.self, forKey: .savingsFund),
                currencyCode: currency,
                notificationsEnabled: notifications,
                envelopeTemplate: try container.decodeIfPresent([Envelope].self, forKey: .envelopeTemplate) ?? Envelope.defaultTemplate,
                debts: try container.decodeIfPresent([Debt].self, forKey: .debts) ?? [],
                payoffStrategy: try container.decodeIfPresent(PayoffStrategy.self, forKey: .payoffStrategy) ?? .avalanche,
                exchangeRates: try container.decodeIfPresent([String: Decimal].self, forKey: .exchangeRates) ?? [:],
                ratesUpdatedAt: try container.decodeIfPresent(Date.self, forKey: .ratesUpdatedAt),
                autoUpdateRates: try container.decodeIfPresent(Bool.self, forKey: .autoUpdateRates) ?? true,
                overdraftLimit: try container.decodeIfPresent(Money.self, forKey: .overdraftLimit) ?? .zero,
                minimumMonthlySpending: try container.decodeIfPresent(Money.self, forKey: .minimumMonthlySpending) ?? .zero
            )
        } else {
            let income = try container.decodeIfPresent(Money.self, forKey: .legacyMonthlyIncome) ?? .zero
            let fixed = try container.decodeIfPresent(Money.self, forKey: .legacyFixedTotal) ?? .zero
            self.init(salaryDay: salaryDay, monthlyIncome: income, fixedExpensesTotal: fixed)
            self.currencyCode = currency
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(salaryDay, forKey: .salaryDay)
        try container.encode(incomes, forKey: .incomes)
        try container.encode(fixedExpenses, forKey: .fixedExpenses)
        try container.encode(fixedExpensesEstimate, forKey: .fixedExpensesEstimate)
        try container.encodeIfPresent(fixedExpensesEstimateCurrency, forKey: .fixedExpensesEstimateCurrency)
        try container.encodeIfPresent(savingsFund, forKey: .savingsFund)
        try container.encode(currencyCode, forKey: .currencyCode)
        try container.encode(notificationsEnabled, forKey: .notificationsEnabled)
        try container.encode(envelopeTemplate, forKey: .envelopeTemplate)
        try container.encode(debts, forKey: .debts)
        try container.encode(payoffStrategy, forKey: .payoffStrategy)
        try container.encode(exchangeRates, forKey: .exchangeRates)
        try container.encodeIfPresent(ratesUpdatedAt, forKey: .ratesUpdatedAt)
        try container.encode(autoUpdateRates, forKey: .autoUpdateRates)
        try container.encode(overdraftLimit, forKey: .overdraftLimit)
        try container.encode(minimumMonthlySpending, forKey: .minimumMonthlySpending)
    }
}
