import XCTest
@testable import PocketCore

final class SharingAndTargetTests: XCTestCase {
    private var market: SpendingCategory {
        var category = SpendingCategory.defaults[0]
        category.sharing = SharingRule(myPercent: 50)
        category.target = CategoryTarget(amount: Money(lira: 4_000), recurrence: .monthly)
        return category
    }
    private var coffee: SpendingCategory { SpendingCategory.defaults[2] }
    private var categories: [SpendingCategory] { [market, coffee] }

    func testSharedExpenseCountsOnlyMyShareInBudget() {
        let groceries = Expense(amount: Money(lira: 1_000), categoryID: market.id)
        XCTAssertEqual(groceries.budgetAmount(in: categories), Money(lira: 500))
        let latte = Expense(amount: Money(lira: 80), categoryID: coffee.id)
        XCTAssertEqual(latte.budgetAmount(in: categories), Money(lira: 80), "Ortak olmayan kategori tam düşer")
        let shampoo = Expense(amount: Money(lira: 200), categoryID: market.id, isShared: false)
        XCTAssertEqual(shampoo.budgetAmount(in: categories), Money(lira: 200), "Harcama bazında bölüşme kapatılabilir")
    }

    func testSettlementBalanceTracksWhoPaid() {
        let iPaid = Expense(amount: Money(lira: 1_000), categoryID: market.id, paidBy: .me)
        let theyPaid = Expense(amount: Money(lira: 600), categoryID: market.id, paidBy: .other)
        let notShared = Expense(amount: Money(lira: 80), categoryID: coffee.id, paidBy: .other)
        XCTAssertEqual(iPaid.settlementEffect(in: categories), Money(lira: 500), "Onun payı bana borç")
        XCTAssertEqual(theyPaid.settlementEffect(in: categories), Money(lira: -300), "Benim payım ona borç")
        XCTAssertEqual(notShared.settlementEffect(in: categories), .zero)
        let balance = BudgetEngine.settlementBalance(expenses: [iPaid, theyPaid, notShared], categories: categories, settled: .zero)
        XCTAssertEqual(balance, Money(lira: 200))
        XCTAssertEqual(BudgetEngine.settlementBalance(expenses: [iPaid, theyPaid], categories: categories, settled: Money(lira: 200)), .zero, "Ödendi deyince sıfırlanır")
    }

    func testTargetsApplyMonthlyOrOnlyInTheirCycle() {
        var once = coffee
        once.target = CategoryTarget(amount: Money(lira: 500), recurrence: .once(cycleID: "2026-10"))
        let cats = [market, once]
        let expenses = [
            Expense(amount: Money(lira: 3_000), categoryID: market.id),
            Expense(amount: Money(lira: 600), categoryID: coffee.id)
        ]
        let october = BudgetEngine.targetStatuses(categories: cats, expenses: expenses, cycleID: "2026-10")
        XCTAssertEqual(october.map(\.category.name), ["Market", "Kahve"])
        XCTAssertEqual(october[0].spent, Money(lira: 1_500), "Ortak kategoride hedefe benim payım sayılır")
        XCTAssertEqual(october[0].remaining, Money(lira: 2_500))
        XCTAssertTrue(october[1].isOver)
        let november = BudgetEngine.targetStatuses(categories: cats, expenses: [], cycleID: "2026-11")
        XCTAssertEqual(november.map(\.category.name), ["Market"], "Tek seferlik hedef sadece kendi ayında")
    }

    func testLegacyExpenseAndCategoryJSONStillDecode() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacyExpense = #"{"id":"00000000-0000-4000-8000-000000000009","amount":{"kurus":8000},"categoryID":"00000000-0000-4000-8000-000000000003","date":"2026-10-09T08:00:00Z"}"#
        let expense = try decoder.decode(Expense.self, from: Data(legacyExpense.utf8))
        XCTAssertEqual(expense.paidBy, .me)
        XCTAssertNil(expense.isShared)
        let legacyCategory = #"{"id":"00000000-0000-4000-8000-000000000001","name":"Market","symbol":"cart.fill","colorToken":"pond","sortOrder":0}"#
        let category = try decoder.decode(SpendingCategory.self, from: Data(legacyCategory.utf8))
        XCTAssertNil(category.target)
        XCTAssertNil(category.sharing)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let roundTrip = try decoder.decode(SpendingCategory.self, from: encoder.encode(market))
        XCTAssertEqual(roundTrip, market)
    }
}
