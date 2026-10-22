import XCTest
@testable import PocketCore

final class ReportTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    func testReportSummarisesEnvelopesCategoriesAndComparison() throws {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000), fixedExpensesTotal: Money(lira: 25_000))
        profile.debts = [Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 400))]
        let categories = SpendingCategory.defaults
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(10, 9))
        let market = categories[0].id, coffee = categories[2].id
        let month = MonthData(
            cycleID: cycle.id,
            expenses: [
                Expense(amount: Money(lira: 3_000), categoryID: market, date: date(10, 2)),
                Expense(amount: Money(lira: 80), categoryID: coffee, date: date(10, 3)),
                Expense(amount: Money(lira: 80), categoryID: coffee, date: date(10, 4))
            ],
            plan: SpendingPlan(envelopes: Envelope.defaultTemplate, extras: [PlannedExtra(name: "Hediye", amount: Money(lira: 1_000))], isConfirmed: true),
            debtAtStart: Money(lira: 2_400)
        )
        let previous = MonthData(cycleID: "2026-09", expenses: [Expense(amount: Money(lira: 5_000), categoryID: market, date: date(9, 10))])

        let report = ReportBuilder.build(cycle: cycle, profile: profile, month: month, categories: categories, previousMonth: previous, debtAtStart: month.debtAtStart, calendar: calendar, now: date(11, 1))

        // Harcanabilir: 60.000 − 25.000 − 400 (kart planı) = 34.600; − 1.000 hediye = 33.600; − %15 birikim (5.040) = 28.560
        XCTAssertEqual(report.available, Money(lira: 28_560))
        XCTAssertEqual(report.spent, Money(lira: 3_160))
        XCTAssertEqual(report.carryOver, Money(lira: 25_400))
        XCTAssertEqual(report.savedThisMonth, Money(lira: 5_040))
        XCTAssertEqual(report.envelopes.map(\.name), ["Temel ihtiyaçlar", "Keyif", "Birikim"])
        XCTAssertEqual(report.envelopes[0].spent, Money(lira: 3_000))
        XCTAssertEqual(report.envelopes[1].spent, Money(lira: 160))
        XCTAssertEqual(report.topCategories.map(\.name), ["Market", "Kahve"])
        XCTAssertEqual(report.topCategories[1].count, 2)
        XCTAssertEqual(report.changeFromPrevious, Money(lira: -1_840))
        XCTAssertEqual(report.debtAtStart, Money(lira: 2_400))
        XCTAssertEqual(report.debtAtEnd, Money(lira: 2_000))
        XCTAssertEqual(report.totalPayments, 0, "Kart takvimde değil; sabit gider kalemi de yok")
        XCTAssertEqual(report.paidPayments, 0)

        var closed = month
        closed.report = report
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(MonthData.self, from: encoder.encode(closed))
        XCTAssertEqual(decoded.report, report)
    }
}
