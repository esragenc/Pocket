import XCTest
@testable import PocketCore

final class PaymentScheduleTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testMonthlyPaymentsLandInsideCycleSortedByDate() {
        let cycle = SalaryCycle(salaryDay: 15, calendar: calendar).cycle(containing: date(2026, 10, 9))
        let rent = FixedExpense(name: "Kira", amount: Money(lira: 20_000), dueDay: 1)
        let netflix = FixedExpense(name: "Netflix", amount: Money(lira: 300), dueDay: 20, isSubscription: true)
        let payments = PaymentSchedule.payments(for: [rent, netflix], in: cycle, paidIDs: [netflix.id], calendar: calendar)
        XCTAssertEqual(payments.map(\.title), ["Netflix", "Kira"])
        XCTAssertEqual(payments[0].dueDate, date(2026, 9, 20, hour: 9))
        XCTAssertEqual(payments[1].dueDate, date(2026, 10, 1, hour: 9))
        XCTAssertTrue(payments[0].isPaid)
        XCTAssertFalse(payments[1].isPaid)
    }

    func testYearlyPaymentOnlyAppearsInItsMonth() {
        let insurance = FixedExpense(name: "Sigorta", amount: Money(lira: 12_000), dueDay: 5, recurrence: .yearly(month: 3))
        let october = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 10, 9))
        let march = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 3, 9))
        XCTAssertTrue(PaymentSchedule.payments(for: [insurance], in: october, paidIDs: [], calendar: calendar).isEmpty)
        XCTAssertEqual(PaymentSchedule.payments(for: [insurance], in: march, paidIDs: [], calendar: calendar).count, 1)
        XCTAssertEqual(insurance.monthlyEquivalent, Money(lira: 1_000))
    }

    func testInactiveExpensesAreSkippedAndDueDayClamps() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 2, 9))
        let old = FixedExpense(name: "Eski", amount: Money(lira: 1), dueDay: 10, isActive: false)
        let endOfMonth = FixedExpense(name: "Fatura", amount: Money(lira: 1), dueDay: 31)
        let payments = PaymentSchedule.payments(for: [old, endOfMonth], in: cycle, paidIDs: [], calendar: calendar)
        XCTAssertEqual(payments.count, 1)
        XCTAssertEqual(payments[0].dueDate, date(2026, 2, 28, hour: 9))
    }

    func testStatusBuckets() {
        let expense = FixedExpense(name: "Su", amount: Money(lira: 1), dueDay: 10)
        let due = PaymentDue(expense: expense, dueDate: date(2026, 10, 10, hour: 9), isPaid: false)
        XCTAssertEqual(due.status(on: date(2026, 10, 8), calendar: calendar), .dueSoon(daysLeft: 2))
        XCTAssertEqual(due.status(on: date(2026, 10, 1), calendar: calendar), .upcoming(daysLeft: 9))
        XCTAssertEqual(due.status(on: date(2026, 10, 12), calendar: calendar), .overdue)
        var paid = due
        paid.isPaid = true
        XCTAssertEqual(paid.status(on: date(2026, 10, 12), calendar: calendar), .paid)
    }

    func testProfileTotalsPreferItemisedExpensesAndReadLegacyFile() throws {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000), fixedExpensesTotal: Money(lira: 30_000))
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 30_000), "Kalem yoksa tahmin kullanılır")
        profile.fixedExpenses = [
            FixedExpense(name: "Kira", amount: Money(lira: 20_000), dueDay: 1),
            FixedExpense(name: "Sigorta", amount: Money(lira: 12_000), dueDay: 5, recurrence: .yearly(month: 3)),
            FixedExpense(name: "Spotify", amount: Money(lira: 100), dueDay: 7, isSubscription: true)
        ]
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 21_100))
        XCTAssertEqual(profile.availableForSpending, Money(lira: 38_900))
        XCTAssertEqual(profile.subscriptionsYearlyTotal, Money(lira: 1_200))

        let legacy = #"{"schemaVersion":1,"salaryDay":1,"monthlyIncome":{"kurus":6000000},"fixedExpensesTotal":{"kurus":3700000},"currencyCode":"TRY"}"#
        let decoded = try JSONDecoder().decode(Profile.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.monthlyIncome, Money(lira: 60_000))
        XCTAssertEqual(decoded.fixedExpensesEstimate, Money(lira: 37_000))
        XCTAssertEqual(decoded.incomes.first?.name, "Maaş")

        let reencoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(reencoded, profile)
    }
}
