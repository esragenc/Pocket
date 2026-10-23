import Foundation

/// Borca yapılan tek ödeme; kart için kullanıcı elle girer ("şu kadar ödedim").
public struct DebtPayment: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var date: Date
    public var amount: Money

    public init(id: UUID = UUID(), date: Date = .now, amount: Money) {
        self.id = id
        self.date = date
        self.amount = amount
    }
}

/// Borç kaydı: kredi kartı, ihtiyaç kredisi, taksitli alışveriş ya da kişiye borç.
/// Örnek: Garanti · kredi kartı · 2.000 kalan · son ödeme 24.
///
/// NOT: Kredi kartında asgari hesabı yok. Kullanıcı aylık ödeme planını kendisi yazar (bütçeden o düşer),
/// bakiyeyi "ödeme kaydet" ile elle günceller. Uygulama ekstre yerine geçmeye çalışmaz.
public struct Debt: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case creditCard, loan, installment, personal
    }

    /// Eski sürümden kalan alan; artık hesapta kullanılmıyor, eski dosyalar okunabilsin diye duruyor.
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
    /// Sadece kart, isteğe bağlı bilgi.
    public var limit: Money?
    /// Sadece kart: ekstre kesim günü.
    public var statementDay: Int?
    /// Son ödeme ya da taksit günü (1...31).
    public var dueDay: Int
    /// Aylık faiz, yüzde olarak (3.75 = %3,75). Taksitte 0.
    public var monthlyRatePercent: Decimal
    /// Kredi ve taksitte taksit; kartta kullanıcının aylık ödeme planı (0 = plan yok, bütçeden düşmez).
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
    /// Kaydedilen ödemeler, yeniden eskiye.
    public var payments: [DebtPayment] = []
    /// Bu döngüde yapılan ödemelerin toplamı. Dosyaya yazılmaz; `Profile.active(in:)` doldurur.
    public var paidThisCycle: Money = .zero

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

    /// Bu ay ekstrede görünecek toplam: devreden bakiye + karta bağlı giderler.
    public var statementBalance: Money { remaining + recurringCharges }

    /// Bu ay bütçeden düşecek ödeme: kullanıcının planı, borçtan fazla olamaz.
    public var plannedPayment: Money {
        switch kind {
        case .creditCard: min(monthlyPayment, statementBalance)
        case .loan, .installment, .personal: min(monthlyPayment, remaining)
        }
    }

    public var lastPayment: DebtPayment? { payments.max { $0.date < $1.date } }

    /// Bu ay bütçeden düşen: ödeme yapıldıysa ödenen tutar, yapılmadıysa plan (varsa). Hangisi büyükse.
    ///
    /// NOT: Plan, ödeme gününe kadar parayı ayırmak için; ödeme kaydedilince gerçek tutar geçer.
    public var budgetDeduction: Money { max(plannedPayment, paidThisCycle) }

    /// Elle ödeme: bakiye düşer, kayıt tutulur.
    public mutating func recordPayment(_ amount: Money, on date: Date = .now) {
        remaining = max(remaining - amount, .zero)
        payments.insert(DebtPayment(date: date, amount: amount), at: 0)
    }

    // NOT: `recurringCharges` her hesapta yeniden türetilir; dosyaya yazılırsa bayatlar. Bu yüzden Codable elle:
    // anahtar listesinde yok, okurken sıfır kalır.
    private enum CodingKeys: String, CodingKey {
        case id, institution, kind, remaining, limit, statementDay, dueDay, monthlyRatePercent, monthlyPayment, remainingInstallments, cardPayoff, isActive, note, currencyCode, payments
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
        payments = try c.decodeIfPresent([DebtPayment].self, forKey: .payments) ?? []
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
        try c.encode(payments, forKey: .payments)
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
