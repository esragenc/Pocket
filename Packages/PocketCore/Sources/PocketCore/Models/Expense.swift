import Foundation

/// Tek bir harcama kaydı.
///
/// NOT: `Identifiable` protokolü SwiftUI listelerinin satırları ayırt etmesi için `id` ister;
/// React'teki `key` prop'unun tip güvenli hali.
public struct Expense: Identifiable, Hashable, Codable, Sendable {
    /// Ortak harcamada parayı kim verdi.
    public enum Payer: String, Codable, Sendable {
        case me, other
    }

    public var id: UUID
    /// Fişteki tam tutar. Bütçeye düşen pay `budgetAmount(in:)` ile hesaplanır.
    public var amount: Money
    public var categoryID: SpendingCategory.ID
    public var date: Date
    public var note: String?
    public var paidBy: Payer
    /// nil: kategorinin kuralına uy. false: bu harcama bölüşülmez (ör. kendi şampuanım).
    public var isShared: Bool?
    /// Yabancı parayla girildiyse fişteki tutar ve birimi; `amount` ana birime çevrilmiş halidir.
    public var originalAmount: Money?
    public var originalCurrency: String?
    /// Kredi kartıyla ödendiyse kartın kimliği. Bütçeye yine harcandığı ay düşer; kart ekstresiyle
    /// karşılaştırmak için kartın altında toplanır.
    public var chargedToDebtID: Debt.ID?

    public init(id: UUID = UUID(), amount: Money, categoryID: SpendingCategory.ID, date: Date = .now, note: String? = nil, paidBy: Payer = .me, isShared: Bool? = nil, originalAmount: Money? = nil, originalCurrency: String? = nil, chargedToDebtID: Debt.ID? = nil) {
        self.id = id
        self.amount = amount
        self.categoryID = categoryID
        self.date = date
        self.note = note
        self.paidBy = paidBy
        self.isShared = isShared
        self.originalAmount = originalAmount
        self.originalCurrency = originalCurrency
        self.chargedToDebtID = chargedToDebtID
    }

    private enum CodingKeys: String, CodingKey { case id, amount, categoryID, date, note, paidBy, isShared, originalAmount, originalCurrency, chargedToDebtID }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            amount: try c.decode(Money.self, forKey: .amount),
            categoryID: try c.decode(SpendingCategory.ID.self, forKey: .categoryID),
            date: try c.decode(Date.self, forKey: .date),
            note: try c.decodeIfPresent(String.self, forKey: .note),
            paidBy: try c.decodeIfPresent(Payer.self, forKey: .paidBy) ?? .me,
            isShared: try c.decodeIfPresent(Bool.self, forKey: .isShared),
            originalAmount: try c.decodeIfPresent(Money.self, forKey: .originalAmount),
            originalCurrency: try c.decodeIfPresent(String.self, forKey: .originalCurrency),
            chargedToDebtID: try c.decodeIfPresent(Debt.ID.self, forKey: .chargedToDebtID)
        )
    }

    /// Bu harcama için geçerli bölüşme kuralı; yoksa nil.
    public func sharingRule(in categories: [SpendingCategory]) -> SharingRule? {
        guard isShared != false, let rule = categories.first(where: { $0.id == categoryID })?.sharing else { return nil }
        return rule
    }

    /// Bütçeden düşen pay: ortaksa yüzdem, değilse tamamı. Kim ödediğinden bağımsız.
    public func budgetAmount(in categories: [SpendingCategory]) -> Money {
        guard let rule = sharingRule(in: categories) else { return amount }
        return amount.percent(rule.myPercent)
    }

    /// Bakiyeye etkisi: ben aldıysam karşı tarafın payı alacağım (+), o aldıysa benim payım borcum (−).
    public func settlementEffect(in categories: [SpendingCategory]) -> Money {
        guard sharingRule(in: categories) != nil else { return .zero }
        let mine = budgetAmount(in: categories)
        switch paidBy {
        case .me: return amount - mine
        case .other: return Money(kurus: -mine.kurus)
        }
    }
}

/// Tek dokunuşla eklenen hazır harcama, örn. "Kahve 80".
public struct QuickTemplate: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var amount: Money
    public var categoryID: SpendingCategory.ID
    public var sortOrder: Int

    public init(id: UUID = UUID(), title: String, amount: Money, categoryID: SpendingCategory.ID, sortOrder: Int) {
        self.id = id
        self.title = title
        self.amount = amount
        self.categoryID = categoryID
        self.sortOrder = sortOrder
    }
}
