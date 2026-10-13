import XCTest
@testable import PocketCore

final class RunwayPlannerTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    func testPlanSplitsFundAndSubtractsCommitments() {
        // 12.000 / 10 ay = 1.200; 400 zorunlu ödeme çıkınca ayda 800 harcanabilir.
        let plan = RunwayPlanner.plan(fund: Money(lira: 12_000), monthlyCommitments: Money(lira: 400), months: 10)
        XCTAssertEqual(plan.monthlyDraw, Money(lira: 1_200))
        XCTAssertEqual(plan.monthlySpendable, Money(lira: 800))
        XCTAssertTrue(plan.isFeasible)
    }

    func testPlanIsInfeasibleWhenCommitmentsExceedDraw() {
        let plan = RunwayPlanner.plan(fund: Money(lira: 3_000), monthlyCommitments: Money(lira: 1_000), months: 6)
        XCTAssertEqual(plan.monthlySpendable, Money(lira: -500))
        XCTAssertFalse(plan.isFeasible)
    }

    func testMonthsFromMonthlySpendingRoundsDown() {
        // 12.000 / (400 + 1.100) = 8 tam ay.
        XCTAssertEqual(RunwayPlanner.months(fund: Money(lira: 12_000), monthlyCommitments: Money(lira: 400), monthlySpending: Money(lira: 1_100)), 8)
        XCTAssertEqual(RunwayPlanner.maximumMonths(fund: Money(lira: 12_000), monthlyCommitments: Money(lira: 400)), 30)
        XCTAssertNil(RunwayPlanner.maximumMonths(fund: Money(lira: 12_000), monthlyCommitments: .zero))
    }

    func testStatusCountsElapsedCycles() {
        let fund = SavingsFund(total: Money(lira: 12_000), startCycleID: "2026-10", plannedMonths: 10)
        let january = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        let status = RunwayPlanner.status(of: fund, currentCycleID: "2027-01", currentCycleStart: january, calendar: calendar)
        XCTAssertEqual(status.monthsElapsed, 3)
        XCTAssertEqual(status.monthsLeft, 7)
        XCTAssertEqual(status.remaining, Money(lira: 8_400))
        XCTAssertEqual(status.endDate, calendar.date(from: DateComponents(year: 2027, month: 8, day: 1)))
        XCTAssertFalse(status.isExhausted)
    }

    func testStatusClampsAfterPlanEnds() {
        let fund = SavingsFund(total: Money(lira: 1_000), startCycleID: "2026-01", plannedMonths: 2)
        let status = RunwayPlanner.status(of: fund, currentCycleID: "2026-06", currentCycleStart: .now, calendar: calendar)
        XCTAssertTrue(status.isExhausted)
        XCTAssertEqual(status.remaining, .zero)
    }

    func testProfileIncomeIncludesConvertedSavingsDraw() {
        // Ana birim GBP, birikim 55.000 TL / 5 ay = 11.000 TL → 1 £ = 55 ₺ ile 200 £.
        let fund = SavingsFund(total: Money(lira: 55_000), currencyCode: "TRY", startCycleID: "2026-10", plannedMonths: 5)
        let profile = Profile(salaryDay: 1, incomes: [], fixedExpensesEstimate: Money(lira: 2_750), fixedExpensesEstimateCurrency: "TRY", savingsFund: fund, currencyCode: "GBP", exchangeRates: ["TRY": 55])
        XCTAssertFalse(profile.hasRegularIncome)
        XCTAssertTrue(profile.usesForeignCurrency)
        XCTAssertEqual(profile.monthlyIncome, Money(lira: 200))
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 50))
        XCTAssertEqual(profile.availableForSpending, Money(lira: 150))
    }

    func testProfileRoundTripsSavingsFund() throws {
        let fund = SavingsFund(total: Money(lira: 9_000), startCycleID: "2026-10", plannedMonths: 9)
        let profile = Profile(salaryDay: 1, incomes: [], savingsFund: fund, currencyCode: "GBP")
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(decoded.savingsFund, fund)
        XCTAssertEqual(decoded.monthlyIncome, Money(lira: 1_000))
    }
}
