import Foundation
import PocketCore

/// Önizlemeler ve manuel denemeler için örnek veri. Gerçek uygulama bunu hiç kullanmaz.
///
/// NOT: `#Preview` blokları Xcode canvas'ında anlık çizim yapar; her view'ın yanında bir tane olur.
/// Veriyi InMemoryRepository'den vermek, diske dokunmadan her durumu (boş, dolu, aşılmış) görmeyi sağlar.
@MainActor
enum PreviewData {
    static let profile = Profile(
        salaryDay: 1,
        incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 60_000))],
        fixedExpenses: [
            FixedExpense(name: "Kira", amount: Money(lira: 25_000), dueDay: 5),
            FixedExpense(name: "Elektrik", amount: Money(lira: 900), dueDay: 18),
            FixedExpense(name: "Netflix", amount: Money(lira: 300), dueDay: 12, isSubscription: true),
            FixedExpense(name: "Spotify", amount: Money(lira: 100), dueDay: 20, isSubscription: true)
        ],
        debts: [
            Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), limit: Money(lira: 60_000), statementDay: 14, dueDay: 24, monthlyRatePercent: 3.75, cardPayoff: .fixed(Money(lira: 1_000))),
            Debt(institution: "Telefon", kind: .installment, remaining: Money(lira: 6_000), dueDay: 9, monthlyPayment: Money(lira: 1_000), remainingInstallments: 6)
        ]
    )

    /// Maaşsız, birikimle idare eden profil: 12.000 £, 10 ay; giderler lira.
    static let savingsProfile = Profile(
        salaryDay: 1,
        incomes: [],
        fixedExpensesEstimate: Money(lira: 16_500),
        fixedExpensesEstimateCurrency: "TRY",
        savingsFund: SavingsFund(total: Money(lira: 12_000), startCycleID: SalaryCycle(salaryDay: 1).cycle(containing: .now).id, plannedMonths: 10),
        currencyCode: "GBP",
        exchangeRates: ["TRY": 55]
    )

    static func savingsState() -> AppState {
        let state = AppState(repository: InMemoryRepository(profile: savingsProfile))
        Task { await state.load() }
        return state
    }

    static func populatedState() -> AppState {
        let categories = SpendingCategory.defaults
        let now = Date.now
        let cycleID = SalaryCycle(salaryDay: 1).cycle(containing: now).id
        let expenses = [
            Expense(amount: Money(lira: 80), categoryID: categories[2].id, date: now.addingTimeInterval(-3_600), note: "Kahve"),
            Expense(amount: Money(lira: 1_240), categoryID: categories[0].id, date: now.addingTimeInterval(-86_400)),
            Expense(amount: Money(lira: 20), categoryID: categories[3].id, date: now.addingTimeInterval(-90_000)),
            Expense(amount: Money(lira: 450), categoryID: categories[1].id, date: now.addingTimeInterval(-172_800), note: "Öğle"),
            Expense(amount: Money(lira: 2_300), categoryID: categories[6].id, date: now.addingTimeInterval(-250_000))
        ]
        let templates = [
            QuickTemplate(title: "Kahve", amount: Money(lira: 80), categoryID: categories[2].id, sortOrder: 0),
            QuickTemplate(title: "Metro", amount: Money(lira: 20), categoryID: categories[3].id, sortOrder: 1)
        ]
        let repository = InMemoryRepository(profile: profile, categories: categories, templates: templates, months: [MonthData(cycleID: cycleID, expenses: expenses)])
        let state = AppState(repository: repository)
        Task { await state.load() }
        return state
    }

    static func freshState() -> AppState {
        let state = AppState(repository: InMemoryRepository(profile: profile))
        Task { await state.load() }
        return state
    }

    static var sampleReport: MonthlyReport {
        let categories = SpendingCategory.defaults
        let cycle = SalaryCycle(salaryDay: 1).cycle(containing: .now)
        let month = MonthData(cycleID: cycle.id, expenses: [
            Expense(amount: Money(lira: 4_200), categoryID: categories[0].id),
            Expense(amount: Money(lira: 1_100), categoryID: categories[1].id),
            Expense(amount: Money(lira: 640), categoryID: categories[2].id)
        ], plan: SpendingPlan(envelopes: Envelope.defaultTemplate, isConfirmed: true), debtAtStart: Money(lira: 9_000))
        return ReportBuilder.build(cycle: cycle, profile: profile, month: month, categories: categories, previousMonth: MonthData(cycleID: "prev", expenses: [Expense(amount: Money(lira: 7_000), categoryID: categories[0].id)]), debtAtStart: month.debtAtStart)
    }

    static let lock = AppLock()

    static func emptyState() -> AppState {
        AppState(repository: InMemoryRepository())
    }
}
