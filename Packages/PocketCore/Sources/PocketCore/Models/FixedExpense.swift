import Foundation

/// Bir kaydın hangi döngülerde geçerli olduğu. İki uç da nil ise süresiz.
/// Döngü kimlikleri "YYYY-MM" biçiminde olduğu için metin karşılaştırması tarih sırasını verir.
///
/// NOT: Ayrı bir struct yerine iki alan da olabilirdi; ama "bu ay geçerli mi?" sorusu gelir, gider ve
/// ileride başka kayıtlar için aynı. Mantığı tek yerde tutmak için küçük bir değer tipi.
public struct ActivePeriod: Hashable, Codable, Sendable {
    /// İlk geçerli döngü; nil ise baştan beri.
    public var startCycleID: String?
    /// Son geçerli döngü (dahil); nil ise süresiz.
    public var endCycleID: String?

    public static let open = ActivePeriod()

    public init(startCycleID: String? = nil, endCycleID: String? = nil) {
        self.startCycleID = startCycleID
        self.endCycleID = endCycleID
    }

    /// Tek döngülük kayıt: bonus, tek seferlik ödeme.
    public static func only(_ cycleID: String) -> ActivePeriod {
        ActivePeriod(startCycleID: cycleID, endCycleID: cycleID)
    }

    public func contains(_ cycleID: String) -> Bool {
        if let startCycleID, cycleID < startCycleID { return false }
        if let endCycleID, cycleID > endCycleID { return false }
        return true
    }

    public var isOpen: Bool { startCycleID == nil && endCycleID == nil }
}

/// Gelir kaynağı: maaş, burs, ek iş. Toplamı aylık geliri verir.
public struct IncomeSource: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Düzenli maaş; bütçe döngüsünün dayanağı.
        case salary
        /// Ek gelir: burs, freelance, aile desteği. Ayrı listelenir.
        case extra
    }

    public var id: UUID
    public var name: String
    public var amount: Money
    /// nil ise ana para birimi. Türk hesabındaki gelir için "TRY".
    public var currencyCode: String?
    public var kind: Kind
    /// Hangi aylarda geliyor; "Kasım'dan itibaren", "sadece Şubat".
    public var period: ActivePeriod

    public init(id: UUID = UUID(), name: String, amount: Money, currencyCode: String? = nil, kind: Kind = .salary, period: ActivePeriod = .open) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currencyCode = currencyCode
        self.kind = kind
        self.period = period
    }

    // NOT: Eski dosyalarda `kind` ve `period` yok. Elle yazılan `init(from:)` eksik alanlara varsayılan verir;
    // Encodable tarafı otomatik kalır. Aynı kalıp Profile'da da var.
    private enum CodingKeys: String, CodingKey { case id, name, amount, currencyCode, kind, period }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            amount: try container.decode(Money.self, forKey: .amount),
            currencyCode: try container.decodeIfPresent(String.self, forKey: .currencyCode),
            kind: try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .salary,
            period: try container.decodeIfPresent(ActivePeriod.self, forKey: .period) ?? .open
        )
    }
}

/// Tekrar sıklığı. Yıllık giderler bütçeye 1/12 olarak yansır, bildirim sadece o ay gelir.
///
/// NOT: `enum` içinde `case yearly(month: Int)` gibi değer taşıyan durumlar (associated value)
/// TypeScript'teki discriminated union'ın karşılığı. `switch` ile açılır ve her durum ele alınmak zorundadır.
public enum Recurrence: Hashable, Codable, Sendable {
    case monthly
    case yearly(month: Int)

    public var isMonthly: Bool {
        if case .monthly = self { return true }
        return false
    }
}

/// Sabit gider: kira, fatura, abonelik. Vade günü ve tekrar bilgisiyle ödeme takvimine girer.
public struct FixedExpense: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    /// Ayın kaçında ödenir (1...31); kısa aylarda son güne çekilir.
    public var dueDay: Int
    public var recurrence: Recurrence
    /// Abonelikler ayrı toplanır: "bu abonelikler sana yılda X" görünümü için.
    public var isSubscription: Bool
    public var isActive: Bool
    /// nil ise ana para birimi.
    public var currencyCode: String?
    /// Hangi aylarda ödeniyor; "okul Şubat'a kadar".
    public var period: ActivePeriod
    /// Bu gider bir kredi kartından çekiliyorsa kartın kimliği. O zaman bütçeden ayrıca düşmez;
    /// kartın dönem borcuna eklenir ve kart ödemesiyle birlikte ödenir.
    public var chargedToDebtID: Debt.ID?

    public init(id: UUID = UUID(), name: String, amount: Money, dueDay: Int, recurrence: Recurrence = .monthly, isSubscription: Bool = false, isActive: Bool = true, currencyCode: String? = nil, period: ActivePeriod = .open, chargedToDebtID: Debt.ID? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.dueDay = min(max(dueDay, 1), 31)
        self.recurrence = recurrence
        self.isSubscription = isSubscription
        self.isActive = isActive
        self.currencyCode = currencyCode
        self.period = period
        self.chargedToDebtID = chargedToDebtID
    }

    private enum CodingKeys: String, CodingKey { case id, name, amount, dueDay, recurrence, isSubscription, isActive, currencyCode, period, chargedToDebtID }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            amount: try container.decode(Money.self, forKey: .amount),
            dueDay: try container.decode(Int.self, forKey: .dueDay),
            recurrence: try container.decodeIfPresent(Recurrence.self, forKey: .recurrence) ?? .monthly,
            isSubscription: try container.decodeIfPresent(Bool.self, forKey: .isSubscription) ?? false,
            isActive: try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true,
            currencyCode: try container.decodeIfPresent(String.self, forKey: .currencyCode),
            period: try container.decodeIfPresent(ActivePeriod.self, forKey: .period) ?? .open,
            chargedToDebtID: try container.decodeIfPresent(Debt.ID.self, forKey: .chargedToDebtID)
        )
    }

    /// Verilen döngüde nakitten çıkan tutar: aylıkta tam, yıllıkta sadece o ay. Projeksiyon için.
    public func cashAmount(inCycleStartingMonth month: Int) -> Money {
        switch recurrence {
        case .monthly: amount
        case .yearly(let dueMonth): dueMonth == month ? amount : .zero
        }
    }

    /// Bütçeye aylık yansıyan tutar: aylıkta aynı, yıllıkta 1/12.
    public var monthlyEquivalent: Money {
        switch recurrence {
        case .monthly: amount
        case .yearly: Money(kurus: amount.kurus / 12)
        }
    }

    /// Yıllık toplam; abonelik görünümü için.
    public var yearlyTotal: Money {
        switch recurrence {
        case .monthly: Money(kurus: amount.kurus * 12)
        case .yearly: amount
        }
    }
}
