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

    public init(
        schemaVersion: Int = 2,
        salaryDay: Int,
        incomes: [IncomeSource],
        fixedExpenses: [FixedExpense] = [],
        fixedExpensesEstimate: Money = .zero,
        currencyCode: String = "TRY",
        notificationsEnabled: Bool = false,
        envelopeTemplate: [Envelope] = Envelope.defaultTemplate,
        debts: [Debt] = [],
        payoffStrategy: PayoffStrategy = .avalanche,
        exchangeRates: [String: Decimal] = [:],
        ratesUpdatedAt: Date? = nil,
        autoUpdateRates: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.salaryDay = min(max(salaryDay, 1), 31)
        self.incomes = incomes
        self.fixedExpenses = fixedExpenses
        self.fixedExpensesEstimate = fixedExpensesEstimate
        self.currencyCode = currencyCode
        self.notificationsEnabled = notificationsEnabled
        self.envelopeTemplate = envelopeTemplate
        self.debts = debts
        self.payoffStrategy = payoffStrategy
        self.exchangeRates = exchangeRates
        self.ratesUpdatedAt = ratesUpdatedAt
        self.autoUpdateRates = autoUpdateRates
    }

    /// Yabancı para birimi kullanılan bir kayıt var mı; yoksa kur çekmeye gerek yok.
    public var usesForeignCurrency: Bool {
        incomes.contains { $0.currencyCode != nil && $0.currencyCode != currencyCode }
            || fixedExpenses.contains { $0.currencyCode != nil && $0.currencyCode != currencyCode }
            || debts.contains { $0.currencyCode != nil && $0.currencyCode != currencyCode }
    }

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

    /// Ana para biriminde aylık gelir; yabancı kaynaklar kurla çevrilir.
    public var monthlyIncome: Money {
        let converter = converter
        return incomes.map { converter.toBase($0.amount, from: $0.currencyCode) }.sum()
    }

    /// Kalem kalem giderler varsa onların aylık karşılığı (ana birimde), yoksa kaba tahmin.
    public var fixedExpensesTotal: Money {
        let active = fixedExpenses.filter(\.isActive)
        let converter = converter
        return active.isEmpty ? fixedExpensesEstimate : active.map { converter.toBase($0.monthlyEquivalent, from: $0.currencyCode) }.sum()
    }

    /// Bu ay bütçeden düşecek borç ödemeleri (asgari ya da taksit), ana birimde.
    public var debtPaymentsTotal: Money {
        let converter = converter
        return debts.filter(\.isActive).map { converter.toBase($0.plannedPayment, from: $0.currencyCode) }.sum()
    }

    /// Sabit giderler ve borç ödemeleri çıkınca harcanabilir tutar. Negatifse "kırmızı mod".
    public var availableForSpending: Money {
        monthlyIncome - fixedExpensesTotal - debtPaymentsTotal
    }

    public var activeDebts: [Debt] {
        debts.filter { $0.isActive && !$0.remaining.isZero }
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
        case schemaVersion, salaryDay, incomes, fixedExpenses, fixedExpensesEstimate, currencyCode, notificationsEnabled, envelopeTemplate, debts, payoffStrategy, exchangeRates, ratesUpdatedAt, autoUpdateRates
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
                currencyCode: currency,
                notificationsEnabled: notifications,
                envelopeTemplate: try container.decodeIfPresent([Envelope].self, forKey: .envelopeTemplate) ?? Envelope.defaultTemplate,
                debts: try container.decodeIfPresent([Debt].self, forKey: .debts) ?? [],
                payoffStrategy: try container.decodeIfPresent(PayoffStrategy.self, forKey: .payoffStrategy) ?? .avalanche,
                exchangeRates: try container.decodeIfPresent([String: Decimal].self, forKey: .exchangeRates) ?? [:],
                ratesUpdatedAt: try container.decodeIfPresent(Date.self, forKey: .ratesUpdatedAt),
                autoUpdateRates: try container.decodeIfPresent(Bool.self, forKey: .autoUpdateRates) ?? true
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
        try container.encode(currencyCode, forKey: .currencyCode)
        try container.encode(notificationsEnabled, forKey: .notificationsEnabled)
        try container.encode(envelopeTemplate, forKey: .envelopeTemplate)
        try container.encode(debts, forKey: .debts)
        try container.encode(payoffStrategy, forKey: .payoffStrategy)
        try container.encode(exchangeRates, forKey: .exchangeRates)
        try container.encodeIfPresent(ratesUpdatedAt, forKey: .ratesUpdatedAt)
        try container.encode(autoUpdateRates, forKey: .autoUpdateRates)
    }
}
