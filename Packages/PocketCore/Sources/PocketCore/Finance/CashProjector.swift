import Foundation

/// Bir döngünün ileriye dönük nakit akışı: ay başı nakit + gelir − sabit gider − borç ödemesi − harcama.
public struct ProjectedMonth: Identifiable, Hashable, Sendable {
    public var id: String { cycleID }
    public var cycleID: String
    public var start: Date
    public var openingCash: Money
    public var income: Money
    public var fixedExpenses: Money
    public var debtPayments: Money
    public var spending: Money
    /// Ay sonunda kalan borç toplamı (ana birimde); borcun eridiğini göstermek için.
    public var debtRemaining: Money

    public var commitments: Money { fixedExpenses + debtPayments }
    public var closingCash: Money { openingCash + income - fixedExpenses - debtPayments - spending }
}

/// Ufuk boyunca ay ay nakit ve özet sinyaller: ilk eksi, en dip, artı hesabı aşan ilk ay.
public struct CashProjection: Hashable, Sendable {
    public var months: [ProjectedMonth]
    public var overdraftLimit: Money

    public var closingCash: Money { months.last?.closingCash ?? .zero }
    public var lowestCash: Money { months.map(\.closingCash).min() ?? .zero }
    /// Nakdin sıfırın altına indiği ilk ay (artı hesap devrede).
    public var firstNegative: ProjectedMonth? { months.first { $0.closingCash.isNegative } }
    /// Artı hesap limitinin de yetmediği ilk ay.
    public var firstBeyondOverdraft: ProjectedMonth? { months.first { $0.closingCash < Money(kurus: -overdraftLimit.kurus) } }
    /// Eksiye düştükten sonra tekrar sıfırın üstüne çıkılan ilk ay; toparlanma noktası.
    public var recovery: ProjectedMonth? {
        guard let negativeIndex = months.firstIndex(where: { $0.closingCash.isNegative }) else { return nil }
        return months[negativeIndex...].first { !$0.closingCash.isNegative }
    }
}

/// Nakit projeksiyonu. Durum tutmaz; profil + başlangıç nakdi + aylık harcama → ay listesi.
///
/// NOT: Harcama sabit bir sayı olarak alınır (kullanıcı kaydırıcıyla oynar). Gelir ve giderler
/// döngüye göre filtrelenir (`Profile.active(in:)`), borçlar ay ay faizle yürütülür. Böylece
/// "okul Şubat'a kadar, maaş Kasım'dan" gibi kırılmalar tabloda gerçek yerinde görünür.
public enum CashProjector {
    public static func project(
        profile: Profile,
        startingCash: Money,
        monthlySpending: Money,
        from cycle: Cycle,
        months count: Int,
        calendar: Calendar = .current
    ) -> CashProjection {
        let salary = SalaryCycle(salaryDay: profile.salaryDay, calendar: calendar)
        let converter = profile.converter
        var debts = profile.debts.filter { $0.isActive && !$0.remaining.isZero }
        var cash = startingCash
        var current = cycle
        var result: [ProjectedMonth] = []

        for _ in 0..<max(count, 1) {
            let active = profile.active(in: current.id)
            let month = calendar.component(.month, from: current.start)
            let income = active.monthlyIncomeFromSources
            let fixed = active.fixedExpenses.filter(\.isActive).isEmpty
                ? active.fixedExpensesTotal
                : active.unlinkedFixedExpenses.filter(\.isActive).map { converter.toBase($0.cashAmount(inCycleStartingMonth: month), from: $0.currencyCode) }.sum()
            for index in debts.indices where debts[index].kind == .creditCard {
                debts[index].recurringCharges = active.recurringCharges(for: debts[index])
            }
            let payments = stepDebts(&debts, converter: converter)
            let projected = ProjectedMonth(
                cycleID: current.id,
                start: current.start,
                openingCash: cash,
                income: income,
                fixedExpenses: fixed,
                debtPayments: payments,
                spending: monthlySpending,
                debtRemaining: debts.map { converter.toBase($0.remaining, from: $0.currencyCode) }.sum()
            )
            result.append(projected)
            cash = projected.closingCash
            current = salary.nextCycle(after: current)
        }
        return CashProjection(months: result, overdraftLimit: profile.overdraftLimit)
    }

    /// Ufuk boyunca nakit hiç `floor`un altına inmesin diye aylık harcama en fazla ne olabilir.
    /// Nakit harcamayla doğrusal azaldığı için kapalı form: her ay k için (nakit_k(0) − floor) / k'nın en küçüğü.
    public static func maximumMonthlySpending(
        profile: Profile,
        startingCash: Money,
        floor: Money,
        from cycle: Cycle,
        months count: Int,
        calendar: Calendar = .current
    ) -> Money {
        let zeroSpend = project(profile: profile, startingCash: startingCash, monthlySpending: .zero, from: cycle, months: count, calendar: calendar)
        let limits = zeroSpend.months.enumerated().map { index, month in
            (month.closingCash.kurus - floor.kurus) / (index + 1)
        }
        return Money(kurus: max(limits.min() ?? 0, 0))
    }

    /// Her borcu bir ay yürütür: faiz işler, planlı ödeme düşer. Toplam ödemeyi ana birimde döner.
    private static func stepDebts(_ debts: inout [Debt], converter: CurrencyConverter) -> Money {
        var total = Money.zero
        for index in debts.indices where !debts[index].statementBalance.isZero {
            var debt = debts[index]
            let interest = Double(debt.remaining.kurus) * debt.monthlyRate
            // Faiz devreden bakiyeye işler; karta bağlı giderler o ay ekstreye eklenir, ödeme ikisini birden karşılar.
            let due = Money(kurus: debt.remaining.kurus + Int(interest.rounded())) + debt.recurringCharges
            debt.remaining = Money(kurus: debt.remaining.kurus + Int(interest.rounded()))
            let payment = min(debt.plannedPayment, due)
            debt.remaining = max(due - payment, .zero)
            if let left = debt.remainingInstallments { debt.remainingInstallments = max(left - 1, 0) }
            debts[index] = debt
            total += converter.toBase(payment, from: debt.currencyCode)
        }
        return total
    }
}
