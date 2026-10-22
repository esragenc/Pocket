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

    func testCardPlannedPaymentIsTheUserPlan() {
        var card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75)
        XCTAssertEqual(card.plannedPayment, .zero, "Plan yoksa bütçeden düşmez")
        card.monthlyPayment = Money(lira: 500)
        XCTAssertEqual(card.plannedPayment, Money(lira: 500))
        card.monthlyPayment = Money(lira: 5_000)
        XCTAssertEqual(card.plannedPayment, Money(lira: 2_000), "Borçtan fazlası düşmez")
        card.recordPayment(Money(lira: 300), on: Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(card.remaining, Money(lira: 1_700))
        XCTAssertEqual(card.lastPayment?.amount, Money(lira: 300))
        card.recordPayment(Money(lira: 9_999))
        XCTAssertEqual(card.remaining, .zero, "Fazla ödeme eksiye düşürmez")
        XCTAssertEqual(card.payments.count, 2)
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

    func testSmallCardPlanTakesYears() {
        // 2.000 borç, %3,75, ayda 100: yaklaşık 38 ay.
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 100))
        let projection = DebtSimulator.project(card, from: date(2026, 10, 9), calendar: calendar)
        XCTAssertFalse(projection.neverEnds)
        XCTAssertGreaterThan(projection.months, 24, "Küçük planla yıllar sürer")
        XCTAssertLessThan(projection.months, 120)
        let noPlan = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75)
        XCTAssertTrue(DebtSimulator.project(noPlan, calendar: calendar).neverEnds, "Plan yoksa bitiş tarihi yok")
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
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 20_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 2_500))
        let savings = DebtSimulator.savings(for: card, extraMonthly: Money(lira: 1_000), from: date(2026, 10, 9), calendar: calendar)
        XCTAssertNotNil(savings)
        XCTAssertGreaterThan(savings?.monthsSaved ?? 0, 0)
        XCTAssertGreaterThan(savings?.interestSaved.kurus ?? 0, 0)

        let cheap = Debt(institution: "Anne", kind: .personal, remaining: Money(lira: 1_000), dueDay: 1, monthlyPayment: Money(lira: 500))
        let loan = Debt(institution: "Kredi", kind: .loan, remaining: Money(lira: 50_000), dueDay: 1, monthlyRatePercent: 2.9, monthlyPayment: Money(lira: 3_000))
        XCTAssertEqual(DebtPlanner.order([cheap, loan, card], by: .avalanche).map(\.institution), ["Garanti", "Kredi", "Anne"])
        XCTAssertEqual(DebtPlanner.order([cheap, loan, card], by: .snowball).map(\.institution), ["Anne", "Garanti", "Kredi"])
        XCTAssertEqual(DebtPlanner.monthlyPayments([cheap, loan, card]), Money(lira: 6_000), "500 + 3.000 + kart planı 2.500")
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

    func testInstallmentDebtsAppearInScheduleButCardsDoNot() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 10, 9))
        let rent = FixedExpense(name: "Kira", amount: Money(lira: 25_000), dueDay: 5)
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 400))
        let phone = Debt(institution: "Telefon", kind: .installment, remaining: Money(lira: 6_000), dueDay: 9, monthlyPayment: Money(lira: 1_000), remainingInstallments: 6)
        let payments = PaymentSchedule.payments(for: [rent], debts: [card, phone], in: cycle, paidIDs: [phone.id], calendar: calendar)
        XCTAssertEqual(payments.map(\.title), ["Kira", "Telefon"], "Kart takvime girmez; Borçlar'da elle ödenir")
        XCTAssertEqual(payments[1].amount, Money(lira: 1_000))
        XCTAssertTrue(payments[1].isDebt)
        XCTAssertTrue(payments[1].isPaid)
    }

    func testProfileWithDebtsRoundTrips() throws {
        var profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000))
        var card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 1_000))
        card.recordPayment(Money(lira: 100), on: Date(timeIntervalSince1970: 1_700_000_000))
        profile.debts = [card]
        profile.payoffStrategy = .snowball
        let decoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(decoded, profile)
    }
}
