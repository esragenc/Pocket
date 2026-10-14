import Foundation

/// Ana ekranın tek sayısını ve ay özetini üreten hesaplar. Durum tutmaz, sadece girdi → çıktı.
public struct BudgetSummary: Hashable, Sendable {
    public var cycle: Cycle
    /// Sabit giderler çıktıktan sonra bu döngüde harcanabilir toplam.
    public var available: Money
    /// Döngü içinde şimdiye kadar harcanan.
    public var spent: Money
    public var spentToday: Money
    public var daysRemaining: Int
    /// Harcanabilir asgari tabanın altında kalınca aradaki fark: bu ay birikimden ya da artı hesaptan
    /// karşılanacak tutar. Sıfırsa borçlanma yok.
    public var borrowing: Money

    public var remaining: Money { available - spent }

    /// Bugün harcanabilecek tutar. Bugünden önceki kalan, bugün dahil kalan güne bölünür;
    /// bugün harcananlar düşülür. Dün az harcadıysan fark otomatik bugüne devreder.
    public var todayAllowance: Money {
        guard daysRemaining > 0 else { return .zero }
        let remainingBeforeToday = available - (spent - spentToday)
        let perDay = Money(kurus: remainingBeforeToday.kurus / daysRemaining)
        return perDay - spentToday
    }

    /// 0...1 arası; halkanın ne kadar dolu çizileceği.
    public var spentFraction: Double {
        guard available.kurus > 0 else { return spent.kurus > 0 ? 1 : 0 }
        return min(Double(spent.kurus) / Double(available.kurus), 1)
    }

    public var isOverBudget: Bool { spent > available }
}

/// Kategori başına harcama; halkanın dilimleri ve rapor için.
public struct CategorySpend: Identifiable, Hashable, Sendable {
    public var id: SpendingCategory.ID { categoryID }
    public var categoryID: SpendingCategory.ID
    public var total: Money
    public var count: Int
}

/// Hedefi olan bir kategorinin bu döngüdeki durumu.
public struct TargetStatus: Identifiable, Hashable, Sendable {
    public var id: SpendingCategory.ID { category.id }
    public var category: SpendingCategory
    public var target: CategoryTarget
    public var spent: Money

    public var remaining: Money { target.amount - spent }
    public var isOver: Bool { spent > target.amount }
    public var fraction: Double {
        guard target.amount.kurus > 0 else { return 0 }
        return min(Double(spent.kurus) / Double(target.amount.kurus), 1)
    }
}

public enum BudgetEngine {
    /// Döngü için harcanabilir: gelir − sabit giderler − planlı ek harcamalar − birikim payı.
    public static func spendable(profile: Profile, plan: SpendingPlan?) -> Money {
        let afterFixed = profile.availableForSpending
        guard let plan else { return afterFixed }
        let afterExtras = afterFixed - plan.extrasTotal
        return afterExtras - EnvelopeAllocator.savingsTotal(plan: plan, available: afterExtras)
    }

    public static func summary(profile: Profile, plan: SpendingPlan? = nil, expenses: [Expense], categories: [SpendingCategory] = [], cycle: Cycle, today: Date, calendar: Calendar = .current) -> BudgetSummary {
        let inCycle = expenses.filter { cycle.contains($0.date) }
        let spent = inCycle.map { $0.budgetAmount(in: categories) }.sum()
        let spentToday = inCycle
            .filter { calendar.isDate($0.date, inSameDayAs: today) }
            .map { $0.budgetAmount(in: categories) }
            .sum()
        // NOT: Taban varsa bütçe sıfıra inmez; kişi zaten harcayacak, uygulama bunu saklamak yerine açığı söyler.
        let raw = spendable(profile: profile, plan: plan)
        let floor = profile.minimumMonthlySpending
        let available = floor.kurus > 0 ? max(raw, floor) : raw
        return BudgetSummary(
            cycle: cycle,
            available: available,
            spent: spent,
            spentToday: spentToday,
            daysRemaining: cycle.daysRemaining(from: today, calendar: calendar),
            borrowing: max(available - raw, .zero)
        )
    }

    /// Kategoriye göre toplamlar (bütçeye düşen paylarla), büyükten küçüğe.
    public static func spendByCategory(_ expenses: [Expense], categories: [SpendingCategory] = []) -> [CategorySpend] {
        // NOT: `Dictionary(grouping:by:)` TypeScript'te elle yazdığın reduce-group'un hazır hali.
        let groups = Dictionary(grouping: expenses, by: \.categoryID)
        return groups
            .map { CategorySpend(categoryID: $0.key, total: $0.value.map { $0.budgetAmount(in: categories) }.sum(), count: $0.value.count) }
            .sorted { $0.total > $1.total }
    }

    /// Bu döngüde hedefi olan kategorilerin durumu.
    public static func targetStatuses(categories: [SpendingCategory], expenses: [Expense], cycleID: String) -> [TargetStatus] {
        let spend = Dictionary(uniqueKeysWithValues: spendByCategory(expenses, categories: categories).map { ($0.categoryID, $0.total) })
        return categories
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { category in
                guard let target = category.target, target.applies(to: cycleID) else { return nil }
                return TargetStatus(category: category, target: target, spent: spend[category.id] ?? .zero)
            }
    }

    /// Ortak bakiye: pozitifse karşı taraf bana borçlu, negatifse ben ona.
    public static func settlementBalance(expenses: [Expense], categories: [SpendingCategory], settled: Money) -> Money {
        expenses.map { $0.settlementEffect(in: categories) }.sum() - settled
    }
}

/// Kural tabanlı kısa öneriler; metin değil tür taşır, arayüz yerelleştirir.
///
/// NOT: Çekirdek metin üretmez; dil arayüzün işi. Enum associated value'ları (tutar, kurum, oran) UI'ya gider.
public struct BudgetAdvice: Identifiable, Hashable, Sendable {
    public enum Level: Hashable, Sendable { case info, warning, critical }
    public enum Kind: Hashable, Sendable {
        case shortfall(gap: Money)
        case subscriptions(yearly: Money)
        case payDebtBeforeSaving(institution: String, monthlyRatePercent: Decimal)
        case minimumOnlyCard(institution: String)
    }
    public var id: String
    public var level: Level
    public var kind: Kind
}

extension BudgetEngine {
    /// Kırmızı mod ve birikim önerileri.
    public static func advice(profile: Profile, plan: SpendingPlan?) -> [BudgetAdvice] {
        var result: [BudgetAdvice] = []
        let available = profile.availableForSpending
        if available.isNegative {
            result.append(BudgetAdvice(id: "red", level: .critical, kind: .shortfall(gap: Money(kurus: -available.kurus))))
            if !profile.subscriptions.isEmpty {
                result.append(BudgetAdvice(id: "subs", level: .warning, kind: .subscriptions(yearly: profile.subscriptionsYearlyTotal)))
            }
            return result
        }
        let expensiveDebt = profile.activeDebts.first { $0.monthlyRatePercent > 2 }
        let savingsPercent = plan?.envelopes.filter(\.isSavings).reduce(0) { total, envelope in
            if case .percent(let p) = envelope.allocation { return total + p }
            return total
        } ?? 0
        if let debt = expensiveDebt, savingsPercent > 10 {
            result.append(BudgetAdvice(id: "avalanche", level: .warning, kind: .payDebtBeforeSaving(institution: debt.institution, monthlyRatePercent: debt.monthlyRatePercent)))
        }
        if let card = profile.activeDebts.first(where: { $0.kind == .creditCard && $0.cardPayoff == .minimum }) {
            result.append(BudgetAdvice(id: "minimum", level: .info, kind: .minimumOnlyCard(institution: card.institution)))
        }
        return result
    }
}
