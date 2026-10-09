import XCTest
@testable import PocketCore

final class EnvelopeTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
    }

    private let template = Envelope.defaultTemplate

    func testPercentAllocationsUseRemainderAfterFixedAmounts() {
        var envelopes = template
        envelopes[2].allocation = .amount(Money(lira: 5_000))
        let planned = EnvelopeAllocator.planned(for: envelopes, available: Money(lira: 35_000))
        XCTAssertEqual(planned[envelopes[2].id], Money(lira: 5_000))
        XCTAssertEqual(planned[envelopes[0].id], Money(lira: 16_500), "55% of 30.000")
        XCTAssertEqual(planned[envelopes[1].id], Money(lira: 9_000), "30% of 30.000")
        XCTAssertEqual(EnvelopeAllocator.percentTotal(of: envelopes), 85)
    }

    func testCategoryRoutesToItsEnvelopeOrFirstSpendingEnvelope() {
        let coffee = SpendingCategory.defaults[2]
        let orphan = SpendingCategory(name: "Yeni", symbol: "star", colorToken: .mauve, sortOrder: 9)
        XCTAssertEqual(EnvelopeAllocator.envelope(for: coffee.id, in: template)?.name, "Keyif")
        XCTAssertEqual(EnvelopeAllocator.envelope(for: orphan.id, in: template)?.name, "Temel ihtiyaçlar")
    }

    func testStatusesComputeSpentRemainingAndAllowances() {
        let plan = SpendingPlan(envelopes: template)
        let coffee = SpendingCategory.defaults[2].id
        let market = SpendingCategory.defaults[0].id
        let expenses = [
            Expense(amount: Money(lira: 300), categoryID: coffee, date: date(1)),
            Expense(amount: Money(lira: 200), categoryID: coffee, date: date(2, hour: 9)),
            Expense(amount: Money(lira: 1_000), categoryID: market, date: date(1))
        ]
        // 10.000 harcanabilir: Temel 5.500, Keyif 3.000, Birikim 1.500. 2 Ekim, 30 gün kaldı.
        let statuses = EnvelopeAllocator.statuses(plan: plan, available: Money(lira: 10_000), expenses: expenses, today: date(2), daysRemaining: 30, calendar: calendar)
        let keyif = statuses[1]
        XCTAssertEqual(keyif.planned, Money(lira: 3_000))
        XCTAssertEqual(keyif.spent, Money(lira: 500))
        XCTAssertEqual(keyif.spentToday, Money(lira: 200))
        XCTAssertEqual(keyif.remaining, Money(lira: 2_500))
        XCTAssertEqual(keyif.todayAllowance, Money(lira: 90) - Money(lira: 200), "(3000-300)/30 - 200")
        XCTAssertEqual(keyif.weeklyAllowance, Money(lira: 500), "2.500 / 5 hafta")
        XCTAssertEqual(statuses[0].spent, Money(lira: 1_000))
        XCTAssertEqual(statuses[2].spent, .zero, "Birikim zarfına harcama düşmez")
        XCTAssertEqual(EnvelopeAllocator.savingsTotal(plan: plan, available: Money(lira: 10_000)), Money(lira: 1_500))
    }

    func testSpendableSubtractsExtrasAndSavings() {
        let profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000), fixedExpensesTotal: Money(lira: 25_000))
        XCTAssertEqual(BudgetEngine.spendable(profile: profile, plan: nil), Money(lira: 35_000))
        let plan = SpendingPlan(envelopes: template, extras: [PlannedExtra(name: "Hediye", amount: Money(lira: 5_000))])
        // 35.000 − 5.000 = 30.000; birikim %15 = 4.500 → 25.500 harcanabilir
        XCTAssertEqual(BudgetEngine.spendable(profile: profile, plan: plan), Money(lira: 25_500))
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(1))
        let summary = BudgetEngine.summary(profile: profile, plan: plan, expenses: [], cycle: cycle, today: date(1), calendar: calendar)
        XCTAssertEqual(summary.available, Money(lira: 25_500))
    }

    func testPlanRoundTripsThroughMonthData() throws {
        let plan = SpendingPlan(envelopes: template, extras: [PlannedExtra(name: "Tatil", amount: Money(lira: 12_000))], isConfirmed: true)
        let month = MonthData(cycleID: "2026-10", plan: plan)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(MonthData.self, from: encoder.encode(month))
        XCTAssertEqual(decoded.plan, plan)
        let legacy = #"{"cycleID":"2026-09","expenses":[]}"#
        XCTAssertNil(try decoder.decode(MonthData.self, from: Data(legacy.utf8)).plan)
    }
}
