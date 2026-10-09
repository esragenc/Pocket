import Foundation

/// Bir zarfın bu döngüdeki durumu: plan, harcanan, kalan ve dönem bazlı paylar.
public struct EnvelopeStatus: Identifiable, Hashable, Sendable {
    public var id: Envelope.ID { envelope.id }
    public var envelope: Envelope
    public var planned: Money
    public var spent: Money
    public var spentToday: Money
    public var daysRemaining: Int

    public var remaining: Money { planned - spent }
    public var isOver: Bool { spent > planned }

    /// 0...1; bar dolgusu.
    public var fraction: Double {
        guard planned.kurus > 0 else { return spent.kurus > 0 ? 1 : 0 }
        return min(Double(spent.kurus) / Double(planned.kurus), 1)
    }

    /// Bugün bu zarftan harcanabilecek; devretme mantığı BudgetSummary ile aynı.
    public var todayAllowance: Money {
        guard daysRemaining > 0 else { return .zero }
        let beforeToday = planned - (spent - spentToday)
        return Money(kurus: beforeToday.kurus / daysRemaining) - spentToday
    }

    /// Kalan haftalara eşit bölünmüş pay; haftalar maaş gününden 7'şer gün sayılır.
    public var weeklyAllowance: Money {
        let weeks = max(Int(ceil(Double(daysRemaining) / 7)), 1)
        return Money(kurus: remaining.kurus / weeks)
    }
}

/// Harcanabilir tutarı zarflara dağıtır ve harcamaları zarflarla eşler.
public enum EnvelopeAllocator {
    /// Her zarfa düşen plan tutarı. Önce sabit tutarlar ayrılır, yüzdeler kalan üzerinden hesaplanır.
    public static func planned(for envelopes: [Envelope], available: Money) -> [Envelope.ID: Money] {
        let fixed = envelopes.compactMap { envelope -> Money? in
            if case .amount(let money) = envelope.allocation { return money }
            return nil
        }.sum()
        let percentBase = max(available - fixed, .zero)
        var result: [Envelope.ID: Money] = [:]
        for envelope in envelopes {
            switch envelope.allocation {
            case .amount(let money): result[envelope.id] = money
            case .percent(let percent): result[envelope.id] = percentBase.percent(percent)
            }
        }
        return result
    }

    /// Yüzdelerin toplamı; şablon düzenlerken 100'ü aşmayı uyarmak için.
    public static func percentTotal(of envelopes: [Envelope]) -> Int {
        envelopes.reduce(0) { total, envelope in
            if case .percent(let percent) = envelope.allocation { return total + percent }
            return total
        }
    }

    /// Kategorinin zarfı. Hiçbir zarfa bağlı değilse ilk harcama zarfına düşer; birikim zarfına asla.
    public static func envelope(for categoryID: SpendingCategory.ID, in envelopes: [Envelope]) -> Envelope? {
        let ordered = envelopes.sorted { $0.sortOrder < $1.sortOrder }
        return ordered.first { $0.categoryIDs.contains(categoryID) } ?? ordered.first { !$0.isSavings }
    }

    /// Tüm zarfların durumu, sıra numarasına göre.
    public static func statuses(plan: SpendingPlan, available: Money, expenses: [Expense], categories: [SpendingCategory] = [], today: Date, daysRemaining: Int, calendar: Calendar = .current) -> [EnvelopeStatus] {
        let plannedAmounts = planned(for: plan.envelopes, available: available)
        var spent: [Envelope.ID: Money] = [:]
        var spentToday: [Envelope.ID: Money] = [:]
        for expense in expenses {
            guard let envelope = envelope(for: expense.categoryID, in: plan.envelopes) else { continue }
            let share = expense.budgetAmount(in: categories)
            spent[envelope.id, default: .zero] += share
            if calendar.isDate(expense.date, inSameDayAs: today) {
                spentToday[envelope.id, default: .zero] += share
            }
        }
        return plan.envelopes
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { envelope in
                EnvelopeStatus(
                    envelope: envelope,
                    planned: plannedAmounts[envelope.id] ?? .zero,
                    spent: spent[envelope.id] ?? .zero,
                    spentToday: spentToday[envelope.id] ?? .zero,
                    daysRemaining: daysRemaining
                )
            }
    }

    /// Birikim zarflarına ayrılan toplam; "bugün kalan" hesabından düşer.
    public static func savingsTotal(plan: SpendingPlan, available: Money) -> Money {
        let plannedAmounts = planned(for: plan.envelopes, available: available)
        return plan.envelopes.filter(\.isSavings).map { plannedAmounts[$0.id] ?? .zero }.sum()
    }
}
