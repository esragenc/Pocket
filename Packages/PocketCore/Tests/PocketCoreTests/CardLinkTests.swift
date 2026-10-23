import XCTest
@testable import PocketCore

final class CardLinkTests: XCTestCase {
    private var card: Debt {
        Debt(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, institution: "Garanti", kind: .creditCard, remaining: Money(lira: 1_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 200))
    }

    func testPaidThenUnpaidRestoresExactly() {
        var debt = card
        var month = MonthData(cycleID: "2026-10")
        let minimum = debt.plannedPayment  // 200
        DebtPaymentLedger.markPaid(&debt, payment: minimum, charges: .zero, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 800))
        XCTAssertEqual(debt.payments.count, 1, "Takvim tiki ödeme kaydı da düşer")
        // İkinci "ödendi" bir şey değiştirmez.
        DebtPaymentLedger.markPaid(&debt, payment: debt.plannedPayment, charges: .zero, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 800))
        DebtPaymentLedger.markUnpaid(&debt, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 1_000), "Küçülmüş asgari değil, düşülen tutar iade edilir")
        XCTAssertTrue(month.paidDebtDeltas.isEmpty)
        XCTAssertTrue(debt.payments.isEmpty, "Geri alınca ödeme kaydı da silinir")
        for _ in 0..<5 {
            DebtPaymentLedger.markPaid(&debt, payment: debt.plannedPayment, charges: .zero, in: &month)
            DebtPaymentLedger.markUnpaid(&debt, in: &month)
        }
        XCTAssertEqual(debt.remaining, Money(lira: 1_000), "Art arda gidiş-geliş borcu eritmez")
    }

    func testAlreadyPaidDoesNotDeduct() {
        var debt = card
        var month = MonthData(cycleID: "2026-10")
        DebtPaymentLedger.markAlreadyPaid(debt.id, in: &month)
        XCTAssertTrue(month.paidFixedExpenseIDs.contains(debt.id))
        DebtPaymentLedger.markUnpaid(&debt, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 1_000))
    }

    func testLinkedFixedExpenseMovesIntoCardStatement() {
        var profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 3_000))], currencyCode: "GBP")
        profile.debts = [card]
        profile.fixedExpenses = [
            FixedExpense(name: "Kira", amount: Money(lira: 1_100), dueDay: 1),
            FixedExpense(name: "Netflix", amount: Money(lira: 10), dueDay: 12, isSubscription: true, chargedToDebtID: card.id)
        ]
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 1_100), "Netflix hesaptan değil karttan çıkar")
        let budgetCard = profile.debtsForBudget[0]
        XCTAssertEqual(budgetCard.recurringCharges, Money(lira: 10))
        XCTAssertEqual(budgetCard.statementBalance, Money(lira: 1_010))
        XCTAssertEqual(budgetCard.plannedPayment, Money(lira: 200), "Kullanıcının planı")
        XCTAssertEqual(profile.debtPaymentsTotal, Money(lira: 200))
        // Plan dönem borcunu aşarsa dönem borcu kadar düşer.
        profile.debts[0].monthlyPayment = Money(lira: 5_000)
        XCTAssertEqual(profile.debtsForBudget[0].plannedPayment, Money(lira: 1_010))
        // Takvimde ne Netflix ne kart ayrı satır değildir; kart Borçlar'da elle ödenir.
        let cycle = SalaryCycle(salaryDay: 1).cycle(containing: .now)
        let payments = PaymentSchedule.payments(for: profile.unlinkedFixedExpenses, debts: profile.debtsForBudget, in: cycle, paidIDs: [])
        XCTAssertEqual(payments.map(\.title), ["Kira"])
    }

    func testPayingCardWithChargesRollsUnpaidChargesIntoBalance() {
        var debt = card   // 1.000 devreden, 10 Netflix → ekstre 1.010, plan 200
        debt.recurringCharges = Money(lira: 10)
        var month = MonthData(cycleID: "2026-10")
        DebtPaymentLedger.markPaid(&debt, payment: debt.plannedPayment, charges: debt.recurringCharges, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 810), "1.000 + 10 − 200")
        DebtPaymentLedger.markUnpaid(&debt, in: &month)
        XCTAssertEqual(debt.remaining, Money(lira: 1_000))
    }

    func testPaidThisCycleDrivesBudgetDeduction() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        var profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 2_000))], currencyCode: "GBP")
        var cardDebt = card   // plan 200
        cardDebt.recordPayment(Money(lira: 350), on: calendar.date(from: DateComponents(year: 2026, month: 10, day: 20))!)
        cardDebt.recordPayment(Money(lira: 50), on: calendar.date(from: DateComponents(year: 2026, month: 9, day: 20))!)
        profile.debts = [cardDebt]
        let october = profile.active(in: "2026-10", calendar: calendar)
        XCTAssertEqual(october.debts[0].paidThisCycle, Money(lira: 350), "Sadece bu döngünün ödemeleri")
        XCTAssertEqual(october.debtPaymentsTotal, Money(lira: 350), "Ödenen plandan büyükse ödenen düşer")
        XCTAssertEqual(october.debtPaidThisCycle, Money(lira: 350))
        let november = profile.active(in: "2026-11", calendar: calendar)
        XCTAssertEqual(november.debts[0].paidThisCycle, .zero)
        XCTAssertEqual(november.debtPaymentsTotal, Money(lira: 200), "Ödeme yoksa plan ayrılır")
        XCTAssertEqual(november.availableForSpending, Money(lira: 1_800))
    }

    func testDebtCodableIgnoresTransientCharges() throws {
        var debt = card
        debt.recurringCharges = Money(lira: 99)
        let decoded = try JSONDecoder().decode(Debt.self, from: JSONEncoder().encode(debt))
        XCTAssertEqual(decoded.recurringCharges, .zero)
        XCTAssertEqual(decoded.remaining, debt.remaining)
        XCTAssertEqual(decoded.id, debt.id)
    }

    func testZeroBalanceCardStaysListed() {
        var profile = Profile(salaryDay: 1, incomes: [], currencyCode: "GBP")
        var paidOff = card
        paidOff.remaining = .zero
        profile.debts = [paidOff, Debt(institution: "Telefon", kind: .installment, remaining: .zero, dueDay: 9, monthlyPayment: Money(lira: 50))]
        XCTAssertEqual(profile.listedDebts.map(\.institution), ["Garanti"])
        XCTAssertTrue(profile.activeDebts.isEmpty)
    }
}
