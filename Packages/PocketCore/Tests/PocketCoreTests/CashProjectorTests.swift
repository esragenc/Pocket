import XCTest
@testable import PocketCore

final class CashProjectorTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }()

    private var october: Cycle {
        SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: calendar.date(from: DateComponents(year: 2026, month: 10, day: 5))!)
    }

    /// Örnek tablo: 5.000 nakit; maaş Kasım'dan 888; okul Şubat'a kadar 1.595; kira 1.100.
    private var profile: Profile {
        Profile(
            salaryDay: 1,
            incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 888), period: ActivePeriod(startCycleID: "2026-11"))],
            fixedExpenses: [
                FixedExpense(name: "Kira", amount: Money(lira: 1_100), dueDay: 1),
                FixedExpense(name: "Okul", amount: Money(lira: 1_595), dueDay: 1, period: ActivePeriod(endCycleID: "2027-02"))
            ],
            currencyCode: "GBP",
            overdraftLimit: Money(lira: 3_000)
        )
    }

    func testPeriodsApplyPerCycle() {
        let projection = CashProjector.project(profile: profile, startingCash: Money(lira: 5_000), monthlySpending: Money(lira: 250), from: october, months: 6, calendar: calendar)
        XCTAssertEqual(projection.months.map(\.cycleID), ["2026-10", "2026-11", "2026-12", "2027-01", "2027-02", "2027-03"])
        XCTAssertEqual(projection.months[0].income, .zero, "Ekim'de maaş yok")
        XCTAssertEqual(projection.months[1].income, Money(lira: 888))
        XCTAssertEqual(projection.months[4].fixedExpenses, Money(lira: 2_695), "Şubat'ta okul hâlâ var")
        XCTAssertEqual(projection.months[5].fixedExpenses, Money(lira: 1_100), "Mart'ta okul bitti")
        // Ekim: 5.000 − 2.695 − 250 = 2.055; Kasım: + 888 − 2.945 = −2; ilk eksi Kasım.
        XCTAssertEqual(projection.months[0].closingCash, Money(lira: 2_055))
        XCTAssertEqual(projection.firstNegative?.cycleID, "2026-11")
        // Aralık −2.059, Ocak −4.116: artı hesap limiti (3.000) Ocak'ta aşılır.
        XCTAssertEqual(projection.firstBeyondOverdraft?.cycleID, "2027-01")
    }

    func testRecoveryAfterSchoolEnds() {
        var profile = profile
        profile.incomes = [IncomeSource(name: "Maaş", amount: Money(lira: 2_000), period: ActivePeriod(startCycleID: "2026-11"))]
        let projection = CashProjector.project(profile: profile, startingCash: Money(lira: 5_000), monthlySpending: Money(lira: 250), from: october, months: 13, calendar: calendar)
        // Ocak'ta eksiye düşer (−780), okul bitince ayda +650 ile Mayıs'ta artıya çıkar.
        XCTAssertEqual(projection.firstNegative?.cycleID, "2027-01")
        XCTAssertEqual(projection.recovery?.cycleID, "2027-05")
        XCTAssertGreaterThan(projection.closingCash, projection.lowestCash)
    }

    func testMaximumSpendingKeepsCashAboveFloor() {
        // 10.000 nakitle 5 ay: sıfır harcamada Şubat sonu 77 kalır → ayda en fazla 15,40.
        let maximum = CashProjector.maximumMonthlySpending(profile: profile, startingCash: Money(lira: 10_000), floor: .zero, from: october, months: 5, calendar: calendar)
        XCTAssertEqual(maximum, Money(kurus: 1_540))
        let projection = CashProjector.project(profile: profile, startingCash: Money(lira: 10_000), monthlySpending: maximum, from: october, months: 5, calendar: calendar)
        XCTAssertFalse(projection.lowestCash.isNegative)
        let tooMuch = CashProjector.project(profile: profile, startingCash: Money(lira: 10_000), monthlySpending: maximum + Money(lira: 1), from: october, months: 5, calendar: calendar)
        XCTAssertTrue(tooMuch.lowestCash.isNegative)
        // 5.000 nakitle sıfır harcama bile yetmez: tavan sıfır, projeksiyon eksiye düşer. Bu "zor dönem".
        XCTAssertEqual(CashProjector.maximumMonthlySpending(profile: profile, startingCash: Money(lira: 5_000), floor: .zero, from: october, months: 6, calendar: calendar), .zero)
    }

    func testDebtsShrinkMonthByMonth() {
        var profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 2_000))], currencyCode: "GBP")
        profile.debts = [Debt(institution: "Telefon", kind: .installment, remaining: Money(lira: 600), dueDay: 9, monthlyPayment: Money(lira: 200), remainingInstallments: 3)]
        let projection = CashProjector.project(profile: profile, startingCash: .zero, monthlySpending: Money(lira: 500), from: october, months: 4, calendar: calendar)
        XCTAssertEqual(projection.months.map(\.debtPayments), [Money(lira: 200), Money(lira: 200), Money(lira: 200), .zero])
        XCTAssertEqual(projection.months[2].debtRemaining, .zero)
        XCTAssertEqual(projection.closingCash, Money(lira: 1_300 * 3 + 1_500))
    }

    func testYearlyExpenseHitsOnlyItsMonth() {
        var profile = Profile(salaryDay: 1, incomes: [], currencyCode: "GBP")
        profile.fixedExpenses = [FixedExpense(name: "Sigorta", amount: Money(lira: 1_200), dueDay: 1, recurrence: .yearly(month: 12))]
        let projection = CashProjector.project(profile: profile, startingCash: Money(lira: 2_000), monthlySpending: .zero, from: october, months: 3, calendar: calendar)
        XCTAssertEqual(projection.months.map(\.fixedExpenses), [.zero, .zero, Money(lira: 1_200)])
    }

    func testSpendingFloorCreatesBorrowingInSummary() {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 1_000), fixedExpensesTotal: Money(lira: 900))
        profile.minimumMonthlySpending = Money(lira: 400)
        let summary = BudgetEngine.summary(profile: profile, expenses: [], cycle: october, today: october.start, calendar: calendar)
        XCTAssertEqual(summary.available, Money(lira: 400), "Taban harcanabilirin (100) üstünde")
        XCTAssertEqual(summary.borrowing, Money(lira: 300))
        profile.minimumMonthlySpending = .zero
        let plain = BudgetEngine.summary(profile: profile, expenses: [], cycle: october, today: october.start, calendar: calendar)
        XCTAssertEqual(plain.available, Money(lira: 100))
        XCTAssertEqual(plain.borrowing, .zero)
    }

    func testLegacyIncomeDecodesWithDefaults() throws {
        let json = #"{"id":"6E5B1A1E-3C1F-4C5D-9B8E-2A1B3C4D5E6F","name":"Maaş","amount":{"kurus":100}}"#
        let income = try JSONDecoder().decode(IncomeSource.self, from: Data(json.utf8))
        XCTAssertEqual(income.kind, .salary)
        XCTAssertTrue(income.period.isOpen)
        XCTAssertTrue(ActivePeriod.only("2027-02").contains("2027-02"))
        XCTAssertFalse(ActivePeriod.only("2027-02").contains("2027-03"))
    }
}
