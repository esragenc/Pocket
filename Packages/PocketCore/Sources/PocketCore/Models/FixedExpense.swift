import Foundation

/// Gelir kaynağı: maaş, burs, ek iş. Toplamı aylık geliri verir.
public struct IncomeSource: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money
    /// nil ise ana para birimi. Türk hesabındaki gelir için "TRY".
    public var currencyCode: String?

    public init(id: UUID = UUID(), name: String, amount: Money, currencyCode: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currencyCode = currencyCode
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

    public init(id: UUID = UUID(), name: String, amount: Money, dueDay: Int, recurrence: Recurrence = .monthly, isSubscription: Bool = false, isActive: Bool = true, currencyCode: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.dueDay = min(max(dueDay, 1), 31)
        self.recurrence = recurrence
        self.isSubscription = isSubscription
        self.isActive = isActive
        self.currencyCode = currencyCode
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
