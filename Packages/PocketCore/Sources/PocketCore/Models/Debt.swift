import Foundation

/// Borç kaydı: kredi kartı, ihtiyaç kredisi, taksitli alışveriş ya da kişiye borç.
/// Örnek: Garanti · kredi kartı · 2.000 kalan · kesim 14 · son ödeme 24.
public struct Debt: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case creditCard, loan, installment, personal
    }

    /// Kredi kartında ay sonunda ne kadar ödeneceği.
    public enum CardPayoff: Hashable, Codable, Sendable {
        case minimum
        case fixed(Money)
        case full
    }

    public var id: UUID
    public var institution: String
    public var kind: Kind
    /// Şu anki toplam borç; kartta dönem borcu.
    public var remaining: Money
    /// Sadece kart: asgari oranını belirler.
    public var limit: Money?
    /// Sadece kart: ekstre kesim günü.
    public var statementDay: Int?
    /// Son ödeme ya da taksit günü (1...31).
    public var dueDay: Int
    /// Aylık faiz, yüzde olarak (3.75 = %3,75). Taksitte 0.
    public var monthlyRatePercent: Decimal
    /// Kredi ve taksitte sabit taksit; kartta `cardPayoff` belirler.
    public var monthlyPayment: Money
    public var remainingInstallments: Int?
    public var cardPayoff: CardPayoff
    public var isActive: Bool
    public var note: String?
    /// nil ise ana para birimi. Türk kartı için "TRY".
    public var currencyCode: String?
    /// Karta bağlı sabit giderlerin aylık toplamı (Netflix, Spotify). Dosyaya yazılmaz; `Profile.debtsForBudget`
    /// her hesapta doldurur. Dönem borcu = devreden bakiye + bu.
    public var recurringCharges: Money = .zero

    public init(
        id: UUID = UUID(),
        institution: String,
        kind: Kind,
        remaining: Money,
        limit: Money? = nil,
        statementDay: Int? = nil,
        dueDay: Int,
        monthlyRatePercent: Decimal = 0,
        monthlyPayment: Money = .zero,
        remainingInstallments: Int? = nil,
        cardPayoff: CardPayoff = .minimum,
        isActive: Bool = true,
        note: String? = nil,
        currencyCode: String? = nil
    ) {
        self.id = id
        self.institution = institution
        self.kind = kind
        self.remaining = remaining
        self.limit = limit
        self.statementDay = statementDay.map { min(max($0, 1), 31) }
        self.dueDay = min(max(dueDay, 1), 31)
        self.monthlyRatePercent = monthlyRatePercent
        self.monthlyPayment = monthlyPayment
        self.remainingInstallments = remainingInstallments
        self.cardPayoff = cardPayoff
        self.isActive = isActive
        self.note = note
        self.currencyCode = currencyCode
    }

    /// BDDK (Ekim 2026): limit 100.000 TL ve altında dönem borcunun %20'si, üstünde %40'ı.
    public static let minimumPaymentLimitThreshold = Money(lira: 100_000)

    /// Bu ay ekstrede görünecek toplam: devreden bakiye + karta bağlı giderler.
    public var statementBalance: Money { remaining + recurringCharges }

    public var minimumPayment: Money {
        guard kind == .creditCard else { return monthlyPayment }
        let percent = (limit ?? .zero) <= Self.minimumPaymentLimitThreshold ? 20 : 40
        return min(statementBalance.percent(percent), statementBalance)
    }

    /// Bu ay bütçeden düşecek ödeme.
    public var plannedPayment: Money {
        switch kind {
        case .creditCard:
            switch cardPayoff {
            case .minimum: return minimumPayment
            case .fixed(let amount): return min(max(amount, minimumPayment), statementBalance)
            case .full: return statementBalance
            }
        case .loan, .installment, .personal:
            return min(monthlyPayment, remaining)
        }
    }

    // NOT: `recurringCharges` her hesapta yeniden türetilir; dosyaya yazılırsa bayatlar. Bu yüzden Codable elle:
    // anahtar listesinde yok, okurken sıfır kalır.
    private enum CodingKeys: String, CodingKey {
        case id, institution, kind, remaining, limit, statementDay, dueDay, monthlyRatePercent, monthlyPayment, remainingInstallments, cardPayoff, isActive, note, currencyCode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            institution: try c.decode(String.self, forKey: .institution),
            kind: try c.decode(Kind.self, forKey: .kind),
            remaining: try c.decode(Money.self, forKey: .remaining),
            limit: try c.decodeIfPresent(Money.self, forKey: .limit),
            statementDay: try c.decodeIfPresent(Int.self, forKey: .statementDay),
            dueDay: try c.decode(Int.self, forKey: .dueDay),
            monthlyRatePercent: try c.decodeIfPresent(Decimal.self, forKey: .monthlyRatePercent) ?? 0,
            monthlyPayment: try c.decodeIfPresent(Money.self, forKey: .monthlyPayment) ?? .zero,
            remainingInstallments: try c.decodeIfPresent(Int.self, forKey: .remainingInstallments),
            cardPayoff: try c.decodeIfPresent(CardPayoff.self, forKey: .cardPayoff) ?? .minimum,
            isActive: try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? true,
            note: try c.decodeIfPresent(String.self, forKey: .note),
            currencyCode: try c.decodeIfPresent(String.self, forKey: .currencyCode)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(institution, forKey: .institution)
        try c.encode(kind, forKey: .kind)
        try c.encode(remaining, forKey: .remaining)
        try c.encodeIfPresent(limit, forKey: .limit)
        try c.encodeIfPresent(statementDay, forKey: .statementDay)
        try c.encode(dueDay, forKey: .dueDay)
        try c.encode(monthlyRatePercent, forKey: .monthlyRatePercent)
        try c.encode(monthlyPayment, forKey: .monthlyPayment)
        try c.encodeIfPresent(remainingInstallments, forKey: .remainingInstallments)
        try c.encode(cardPayoff, forKey: .cardPayoff)
        try c.encode(isActive, forKey: .isActive)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(currencyCode, forKey: .currencyCode)
    }

    /// Aylık faiz oranı 0...1 arası.
    public var monthlyRate: Double {
        NSDecimalNumber(decimal: monthlyRatePercent).doubleValue / 100
    }

    /// Taksitli alışveriş kısayolu: faizsiz, N eşit taksit, bugünün gününde.
    public static func installment(title: String, total: Money, count: Int, dueDay: Int) -> Debt {
        let count = max(count, 1)
        return Debt(
            institution: title,
            kind: .installment,
            remaining: total,
            dueDay: dueDay,
            monthlyRatePercent: 0,
            monthlyPayment: Money(kurus: Int((Double(total.kurus) / Double(count)).rounded(.up))),
            remainingInstallments: count
        )
    }
}
