import Foundation

/// Bir döngünün kapanış raporu. Ay dosyasında saklanır, Geçmiş ekranından açılır.
public struct MonthlyReport: Hashable, Codable, Sendable {
    public struct EnvelopeLine: Hashable, Codable, Sendable {
        public var name: String
        public var colorToken: CategoryColorToken
        public var planned: Money
        public var spent: Money
        public var isSavings: Bool
    }

    public struct CategoryLine: Hashable, Codable, Sendable {
        public var categoryID: SpendingCategory.ID
        public var name: String
        public var colorToken: CategoryColorToken
        public var symbol: String
        public var total: Money
        public var count: Int
    }

    public var cycleID: String
    public var generatedAt: Date
    public var income: Money
    public var fixedTotal: Money
    public var debtPayments: Money
    public var extrasTotal: Money
    public var available: Money
    public var spent: Money
    public var envelopes: [EnvelopeLine]
    public var topCategories: [CategoryLine]
    public var expenseCount: Int
    /// Önceki döngüde harcanan; yoksa nil.
    public var previousSpent: Money?
    public var paidPayments: Int
    public var totalPayments: Int
    /// Döngü başındaki toplam borç ve sonundaki.
    public var debtAtStart: Money?
    public var debtAtEnd: Money

    public var carryOver: Money { available - spent }
    public var savedThisMonth: Money { envelopes.filter(\.isSavings).map(\.planned).sum() }

    public var changeFromPrevious: Money? {
        previousSpent.map { spent - $0 }
    }
}

/// Raporu hesaplar. Ay kapanırken ya da Geçmiş ekranında istek üzerine çağrılır.
public enum ReportBuilder {
    public static func build(
        cycle: Cycle,
        profile: Profile,
        month: MonthData,
        categories: [SpendingCategory],
        previousMonth: MonthData?,
        debtAtStart: Money?,
        calendar: Calendar = .current,
        now: Date = .now
    ) -> MonthlyReport {
        // NOT: Rapor o döngüde geçerli gelir ve giderlerle hesaplanır; süreli kayıtlar ("okul Şubat'a kadar") doğru aya düşer.
        let profile = profile.active(in: cycle.id)
        let plan = month.plan ?? SpendingPlan(envelopes: profile.envelopeTemplate)
        let afterExtras = profile.availableForSpending - plan.extrasTotal
        let available = BudgetEngine.spendable(profile: profile, plan: plan)
        let spent = month.expenses.map { $0.budgetAmount(in: categories) }.sum()

        let statuses = EnvelopeAllocator.statuses(plan: plan, available: afterExtras, expenses: month.expenses, categories: categories, today: cycle.end, daysRemaining: 0, calendar: calendar)
        let envelopeLines = statuses.map {
            MonthlyReport.EnvelopeLine(name: $0.envelope.name, colorToken: $0.envelope.colorToken, planned: $0.planned, spent: $0.spent, isSavings: $0.envelope.isSavings)
        }

        let categoryLines = BudgetEngine.spendByCategory(month.expenses, categories: categories)
            .prefix(5)
            .map { spend -> MonthlyReport.CategoryLine in
                let category = categories.first { $0.id == spend.categoryID }
                return MonthlyReport.CategoryLine(
                    categoryID: spend.categoryID,
                    name: category?.name ?? "Diğer",
                    colorToken: category?.colorToken ?? .cognac,
                    symbol: category?.symbol ?? "questionmark",
                    total: spend.total,
                    count: spend.count
                )
            }

        let payments = PaymentSchedule.payments(for: profile.unlinkedFixedExpenses, debts: profile.debtsForBudget, in: cycle, paidIDs: month.paidFixedExpenseIDs, calendar: calendar)

        return MonthlyReport(
            cycleID: cycle.id,
            generatedAt: now,
            income: profile.monthlyIncome,
            fixedTotal: profile.fixedExpensesTotal,
            debtPayments: profile.debtPaymentsTotal,
            extrasTotal: plan.extrasTotal,
            available: available,
            spent: spent,
            envelopes: envelopeLines,
            topCategories: Array(categoryLines),
            expenseCount: month.expenses.count,
            previousSpent: previousMonth.map { $0.expenses.map { $0.budgetAmount(in: categories) }.sum() },
            paidPayments: payments.filter(\.isPaid).count,
            totalPayments: payments.count,
            debtAtStart: debtAtStart,
            debtAtEnd: profile.activeDebts.map(\.remaining).sum()
        )
    }
}
