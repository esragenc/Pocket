import Foundation

/// Birikimle idare planı: "N ay sürsün" dersen aylık harcanabilir, "ayda X harcarım" dersen kaç ay süreceği.
public struct RunwayPlan: Hashable, Sendable {
    public var months: Int
    /// Birikimden her ay çekilecek pay.
    public var monthlyDraw: Money
    /// Sabit giderler + borç ödemeleri, aylık.
    public var monthlyCommitments: Money
    /// Zorunlu ödemeler çıktıktan sonra ayda harcanabilecek. Negatifse plan tutmuyor.
    public var monthlySpendable: Money { monthlyDraw - monthlyCommitments }
    public var isFeasible: Bool { !monthlySpendable.isNegative }
}

/// Planın bugünkü durumu: ne kaldı, kaç ay var, ne zaman biter.
public struct RunwayStatus: Hashable, Sendable {
    public var monthsElapsed: Int
    public var plannedMonths: Int
    /// Birikimin kendi para biriminde.
    public var remaining: Money
    public var monthlyDraw: Money
    /// Planın bittiği döngünün başlangıcı; o ayda artık pay düşmez.
    public var endDate: Date?

    public var monthsLeft: Int { max(plannedMonths - monthsElapsed, 0) }
    public var isExhausted: Bool { monthsLeft == 0 }
}

/// Toplu birikimi aylara bölen saf hesaplar. Durum tutmaz; girdi aynıysa çıktı aynı.
///
/// NOT: Hepsi ana para biriminde çalışır; çevirmeyi çağıran yapar (`Profile.converter`). Böylece
/// hesap kur tablosundan bağımsız kalır ve test etmesi kolaydır.
public enum RunwayPlanner {
    /// "N ay idare etsin": birikim N'e bölünür, zorunlu ödemeler düşülür.
    public static func plan(fund: Money, monthlyCommitments: Money, months: Int) -> RunwayPlan {
        let months = max(months, 1)
        return RunwayPlan(months: months, monthlyDraw: Money(kurus: fund.kurus / months), monthlyCommitments: monthlyCommitments)
    }

    /// "Ayda X harcarım": birikim kaç ay yeter. Aylık toplam sıfırsa sonsuz, nil döner.
    public static func months(fund: Money, monthlyCommitments: Money, monthlySpending: Money) -> Int? {
        let monthlyTotal = monthlyCommitments + monthlySpending
        guard monthlyTotal.kurus > 0, fund.kurus > 0 else { return nil }
        return fund.kurus / monthlyTotal.kurus
    }

    /// Hiç keyif harcaması yapmadan en fazla kaç ay; zorunlu ödeme yoksa nil (sınırsız).
    public static func maximumMonths(fund: Money, monthlyCommitments: Money) -> Int? {
        months(fund: fund, monthlyCommitments: monthlyCommitments, monthlySpending: .zero)
    }

    /// Planın verilen döngüdeki durumu. Kalan = toplam − geçen ay × aylık pay; harcama sapmaları aylık raporda görünür.
    public static func status(of fund: SavingsFund, currentCycleID: String, currentCycleStart: Date, calendar: Calendar = .current) -> RunwayStatus {
        let elapsed = min(max(monthsBetween(fund.startCycleID, currentCycleID), 0), fund.plannedMonths)
        let drawn = Money(kurus: fund.monthlyDraw.kurus * elapsed)
        let monthsLeft = fund.plannedMonths - elapsed
        return RunwayStatus(
            monthsElapsed: elapsed,
            plannedMonths: fund.plannedMonths,
            remaining: max(fund.total - drawn, .zero),
            monthlyDraw: fund.monthlyDraw,
            endDate: calendar.date(byAdding: .month, value: monthsLeft, to: currentCycleStart)
        )
    }

    /// "2026-10" → "2027-01" arası 3 ay. Döngü kimlikleri ay bazlı olduğu için takvime gerek yok.
    static func monthsBetween(_ fromID: String, _ toID: String) -> Int {
        guard let from = yearMonth(fromID), let to = yearMonth(toID) else { return 0 }
        return (to.year - from.year) * 12 + (to.month - from.month)
    }

    private static func yearMonth(_ id: String) -> (year: Int, month: Int)? {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return (parts[0], parts[1])
    }
}
