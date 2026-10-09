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

    public var minimumPayment: Money {
        guard kind == .creditCard else { return monthlyPayment }
        let percent = (limit ?? .zero) <= Self.minimumPaymentLimitThreshold ? 20 : 40
        return min(remaining.percent(percent), remaining)
    }

    /// Bu ay bütçeden düşecek ödeme.
    public var plannedPayment: Money {
        switch kind {
        case .creditCard:
            switch cardPayoff {
            case .minimum: return minimumPayment
            case .fixed(let amount): return min(max(amount, minimumPayment), remaining)
            case .full: return remaining
            }
        case .loan, .installment, .personal:
            return min(monthlyPayment, remaining)
        }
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
