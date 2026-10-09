import XCTest
@testable import PocketCore

final class BudgetEngineTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
    }

    private let category = SpendingCategory.defaults[0]

    private var profile: Profile {
        Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000), fixedExpensesTotal: Money(lira: 29_000))
    }

    func testTodayAllowanceSpreadsRemainingOverRemainingDays() {
        // 31.000 harcanabilir, 31 gün: günde 1.000. 1 Ekim'de hiç harcama yoksa bugünlük 1.000.
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(1))
        let summary = BudgetEngine.summary(profile: profile, expenses: [], cycle: cycle, today: date(1), calendar: calendar)
        XCTAssertEqual(summary.todayAllowance, Money(lira: 1_000))
        XCTAssertEqual(summary.daysRemaining, 31)
    }

    func testUnderspendingCarriesOverToNextDay() {
        // 1 Ekim'de 400 harcandı. 2 Ekim: kalan 30.600 / 30 gün = 1.020.
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2))
        let expenses = [Expense(amount: Money(lira: 400), categoryID: category.id, date: date(1))]
        let summary = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: date(2), calendar: calendar)
        XCTAssertEqual(summary.todayAllowance, Money(lira: 1_020))
    }

    func testTodaysSpendingReducesTodayAllowance() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(1))
        let expenses = [Expense(amount: Money(lira: 250), categoryID: category.id, date: date(1, hour: 9))]
        let summary = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: date(1), calendar: calendar)
        XCTAssertEqual(summary.spentToday, Money(lira: 250))
        XCTAssertEqual(summary.todayAllowance, Money(lira: 750))
    }

    func testExpensesOutsideCycleAreIgnored() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(5))
        let september = calendar.date(from: DateComponents(year: 2026, month: 9, day: 20))!
        let expenses = [Expense(amount: Money(lira: 999), categoryID: category.id, date: september)]
        let summary = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: date(5), calendar: calendar)
        XCTAssertEqual(summary.spent, .zero)
    }

    func testSpendByCategorySortsDescending() {
        let other = SpendingCategory.defaults[1]
        let expenses = [
            Expense(amount: Money(lira: 100), categoryID: category.id),
            Expense(amount: Money(lira: 300), categoryID: other.id),
            Expense(amount: Money(lira: 50), categoryID: category.id)
        ]
        let spend = BudgetEngine.spendByCategory(expenses)
        XCTAssertEqual(spend.map(\.categoryID), [other.id, category.id])
        XCTAssertEqual(spend[1].total, Money(lira: 150))
        XCTAssertEqual(spend[1].count, 2)
    }
}
