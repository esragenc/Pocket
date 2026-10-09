import XCTest
@testable import PocketCore

final class DebtTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func testCardMinimumFollowsLimitThreshold() {
        let small = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), limit: Money(lira: 60_000), statementDay: 14, dueDay: 24, monthlyRatePercent: 3.75)
        XCTAssertEqual(small.minimumPayment, Money(lira: 400), "%20")
        let big = Debt(institution: "Akbank", kind: .creditCard, remaining: Money(lira: 10_000), limit: Money(lira: 150_000), dueDay: 5, monthlyRatePercent: 4.25)
        XCTAssertEqual(big.minimumPayment, Money(lira: 4_000), "%40")
        XCTAssertEqual(small.plannedPayment, Money(lira: 400))
        var fixed = small
        fixed.cardPayoff = .fixed(Money(lira: 100))
        XCTAssertEqual(fixed.plannedPayment, Money(lira: 400), "Sabit tutar asgarinin altına inemez")
        fixed.cardPayoff = .full
        XCTAssertEqual(fixed.plannedPayment, Money(lira: 2_000))
    }

    func testProjectionMatchesRoadmapCalculator() {
        // Yol haritası sayfasındaki hesaplayıcı: 20.000 borç, %3,75, 2.500 ödeme → 10 ay, ~4.231 faiz.
        let loan = Debt(institution: "Kredi", kind: .loan, remaining: Money(lira: 20_000), dueDay: 1, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 2_500))
        let projection = DebtSimulator.project(loan, from: date(2026, 10, 9), calendar: calendar)
        XCTAssertEqual(projection.months, 10)
        XCTAssertEqual(Double(projection.totalInterest.kurus) / 100, 4_231, accuracy: 5)
        XCTAssertEqual(projection.payoffDate, calendar.date(byAdding: .month, value: 10, to: date(2026, 10, 9)))
        XCTAssertFalse(projection.neverEnds)
    }

    func testMinimumOnlyCardEventuallyEnds() {
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), limit: Money(lira: 60_000), dueDay: 24, monthlyRatePercent: 3.75)
        let projection = DebtSimulator.project(card, from: date(2026, 10, 9), calendar: calendar)
        XCTAssertFalse(projection.neverEnds)
        XCTAssertGreaterThan(projection.months, 24, "Sadece asgari ile yıllar sürer")
        XCTAssertLessThan(projection.months, 120)
    }

    func testPaymentBelowInterestNeverEnds() {
        let loan = Debt(institution: "Kredi", kind: .loan, remaining: Money(lira: 20_000), dueDay: 1, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 700))
        XCTAssertTrue(DebtSimulator.project(loan, calendar: calendar).neverEnds)
    }

    func testInstallmentIsInterestFreeAndEndsOnCount() {
        let phone = Debt.installment(title: "Telefon", total: Money(lira: 6_000), count: 6, dueDay: 9)
        XCTAssertEqual(phone.monthlyPayment, Money(lira: 1_000))
        let projection = DebtSimulator.project(phone, from: date(2026, 10, 9), calendar: calendar)
        XCTAssertEqual(projection.months, 6)
        XCTAssertEqual(projection.totalInterest, .zero)
    }

    func testExtraPaymentSavingsAndStrategies() {
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 20_000), limit: Money(lira: 60_000), dueDay: 24, monthlyRatePercent: 3.75, cardPayoff: .fixed(Money(lira: 2_500)))
        let savings = DebtSimulator.savings(for: card, extraMonthly: Money(lira: 1_000), from: date(2026, 10, 9), calendar: calendar)
        XCTAssertNotNil(savings)
        XCTAssertGreaterThan(savings?.monthsSaved ?? 0, 0)
        XCTAssertGreaterThan(savings?.interestSaved.kurus ?? 0, 0)

        let cheap = Debt(institution: "Anne", kind: .personal, remaining: Money(lira: 1_000), dueDay: 1, monthlyPayment: Money(lira: 500))
        let loan = Debt(institution: "Kredi", kind: .loan, remaining: Money(lira: 50_000), dueDay: 1, monthlyRatePercent: 2.9, monthlyPayment: Money(lira: 3_000))
        XCTAssertEqual(DebtPlanner.order([cheap, loan, card], by: .avalanche).map(\.institution), ["Garanti", "Kredi", "Anne"])
        XCTAssertEqual(DebtPlanner.order([cheap, loan, card], by: .snowball).map(\.institution), ["Anne", "Garanti", "Kredi"])
        XCTAssertEqual(DebtPlanner.monthlyPayments([cheap, loan, card]), Money(lira: 7_500), "Kartta sabit 2.500 asgari 4.000'in altında kalamaz")
        XCTAssertNotNil(DebtSimulator.debtFreeDate(for: [cheap, loan, card], from: date(2026, 10, 9), calendar: calendar))
    }

    func testDebtsReduceSpendableAndTriggerRedMode() {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 40_000), fixedExpensesTotal: Money(lira: 30_000))
        profile.debts = [Debt(institution: "Kredi", kind: .loan, remaining: Money(lira: 50_000), dueDay: 1, monthlyRatePercent: 2.9, monthlyPayment: Money(lira: 12_000))]
        XCTAssertEqual(profile.availableForSpending, Money(lira: -2_000))
        let advice = BudgetEngine.advice(profile: profile, plan: nil)
        XCTAssertEqual(advice.first?.level, .critical)
        XCTAssertEqual(advice.first?.kind, .shortfall(gap: Money(lira: 2_000)))
    }

    func testDebtPaymentsAppearInSchedule() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 10, 9))
        let rent = FixedExpense(name: "Kira", amount: Money(lira: 25_000), dueDay: 5)
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), limit: Money(lira: 60_000), statementDay: 14, dueDay: 24, monthlyRatePercent: 3.75)
        let payments = PaymentSchedule.payments(for: [rent], debts: [card], in: cycle, paidIDs: [card.id], calendar: calendar)
        XCTAssertEqual(payments.map(\.title), ["Kira", "Garanti"])
        XCTAssertEqual(payments[1].amount, Money(lira: 400))
        XCTAssertTrue(payments[1].isDebt)
        XCTAssertTrue(payments[1].isPaid)
    }

    func testProfileWithDebtsRoundTrips() throws {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000))
        profile.debts = [Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), limit: Money(lira: 60_000), statementDay: 14, dueDay: 24, monthlyRatePercent: 3.75, cardPayoff: .fixed(Money(lira: 1_000)))]
        profile.payoffStrategy = .snowball
        let decoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(decoded, profile)
    }
}
