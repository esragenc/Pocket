import Foundation

/// Bir borcun ay ay simülasyon sonucu.
public struct DebtProjection: Hashable, Sendable {
    public var months: Int
    public var payoffDate: Date?
    public var totalInterest: Money
    /// Ödeme faizi bile karşılamıyorsa borç hiç bitmez.
    public var neverEnds: Bool

    public static let none = DebtProjection(months: 0, payoffDate: nil, totalInterest: .zero, neverEnds: false)
}

/// Borç kapanış simülasyonu. Her ay: bakiye × (1 + faiz) − ödeme, sıfırın altına inene kadar.
///
/// NOT: Hesap tamamen saf: aynı girdi her zaman aynı çıktı. Bu yüzden testi kolay,
/// yol haritası sayfasındaki JavaScript hesaplayıcısıyla birebir aynı mantık.
public enum DebtSimulator {
    private static let maxMonths = 1200

    public static func project(_ debt: Debt, extraMonthly: Money = .zero, from start: Date = .now, calendar: Calendar = .current) -> DebtProjection {
        // NOT: Karta bağlı aylık giderler burada sayılmaz; "borçsuz tarih" devreden bakiyeyi kapatma tarihidir.
        var debt = debt
        debt.recurringCharges = .zero
        var balance = Double(debt.remaining.kurus)
        guard balance > 0 else { return .none }
        let rate = debt.monthlyRate
        var months = 0
        var interest = 0.0
        while balance > 0.5 {
            let monthInterest = balance * rate
            let due = balance + monthInterest
            // NOT: Son ayda ödeme, faiz dahil kalanı kapatır; yoksa kuruşluk bakiye aylarca sürüklenir.
            let planned = Double(paymentFor(debt, balance: Money(kurus: Int(due.rounded())), extra: extraMonthly).kurus)
            // NOT: Bakiye 1 liranın altına inince asgari yüzdesi sıfıra yuvarlanır; o ay kalan tamamen kapatılır.
            let payment = due <= 100 ? due : min(planned, due)
            if payment <= 0 || (rate > 0 && monthInterest >= payment) {
                return DebtProjection(months: 0, payoffDate: nil, totalInterest: .zero, neverEnds: true)
            }
            interest += monthInterest
            balance = due - payment
            months += 1
            if months > maxMonths {
                return DebtProjection(months: 0, payoffDate: nil, totalInterest: .zero, neverEnds: true)
            }
        }
        let payoff = calendar.date(byAdding: .month, value: months, to: start)
        return DebtProjection(months: months, payoffDate: payoff, totalInterest: Money(kurus: Int(interest.rounded())), neverEnds: false)
    }

    /// Kartta asgari, bakiye küçüldükçe küçülür; bu yüzden ödeme o ayın faiz dahil borcuna göre yeniden hesaplanır.
    private static func paymentFor(_ debt: Debt, balance: Money, extra: Money) -> Money {
        var snapshot = debt
        snapshot.remaining = balance
        return snapshot.plannedPayment + extra
    }

    /// Tüm borçlar bitince: en geç kapanan borcun tarihi.
    public static func debtFreeDate(for debts: [Debt], from start: Date = .now, calendar: Calendar = .current) -> Date? {
        debts
            .filter { $0.isActive && !$0.remaining.isZero }
            .compactMap { project($0, from: start, calendar: calendar).payoffDate }
            .max()
    }

    /// Ek ödemenin kazandırdığı: kaç ay erken, ne kadar az faiz.
    public static func savings(for debt: Debt, extraMonthly: Money, from start: Date = .now, calendar: Calendar = .current) -> (monthsSaved: Int, interestSaved: Money)? {
        let base = project(debt, from: start, calendar: calendar)
        let faster = project(debt, extraMonthly: extraMonthly, from: start, calendar: calendar)
        guard !base.neverEnds, !faster.neverEnds else { return nil }
        return (base.months - faster.months, base.totalInterest - faster.totalInterest)
    }
}

/// Borç kapatma sırası.
public enum PayoffStrategy: String, Codable, CaseIterable, Sendable {
    /// Çığ: en yüksek faizli önce; toplam faiz en az.
    case avalanche
    /// Kartopu: en küçük bakiye önce; hızlı zafer, motivasyon.
    case snowball
}

public enum DebtPlanner {
    /// Ek ödemenin önce hangi borca gideceği sırası.
    public static func order(_ debts: [Debt], by strategy: PayoffStrategy) -> [Debt] {
        let active = debts.filter { $0.isActive && !$0.remaining.isZero }
        switch strategy {
        case .avalanche:
            return active.sorted { ($0.monthlyRatePercent, $1.remaining.kurus) > ($1.monthlyRatePercent, $0.remaining.kurus) }
        case .snowball:
            return active.sorted { $0.remaining < $1.remaining }
        }
    }

    /// Bütçeden bu ay düşecek toplam borç ödemesi.
    public static func monthlyPayments(_ debts: [Debt]) -> Money {
        debts.filter(\.isActive).map(\.plannedPayment).sum()
    }
}
