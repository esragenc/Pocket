import XCTest
@testable import PocketCore

final class MoneyTests: XCTestCase {
    func testArithmeticAndSplit() {
        XCTAssertEqual(Money(lira: 10) + Money(kurus: 50), Money(kurus: 1_050))
        XCTAssertEqual(Money(lira: 100).split(into: 3), [Money(kurus: 3_334), Money(kurus: 3_333), Money(kurus: 3_333)])
        XCTAssertEqual(Money(lira: 100).split(into: 3).sum(), Money(lira: 100))
        XCTAssertEqual(Money(lira: 200).percent(20), Money(lira: 40))
    }

    func testParserAcceptsCommaAndDot() {
        XCTAssertEqual(MoneyParser.parse("80,5"), Money(kurus: 8_050))
        XCTAssertEqual(MoneyParser.parse("1.250"), Money(lira: 1_250))
        XCTAssertEqual(MoneyParser.parse("12.5"), Money(lira: 125), "Nokta binlik ayırıcı sayılır, numpad virgül üretir")
        XCTAssertNil(MoneyParser.parse(""))
        XCTAssertNil(MoneyParser.parse("abc"))
    }

    func testTurkishFormatting() {
        let locale = Locale(identifier: "tr_TR")
        XCTAssertEqual(Money(lira: 1_250).formatted(locale: locale), "1.250 ₺")
        XCTAssertEqual(Money(kurus: 123_456).roundedToLira, Money(lira: 1_234))
        XCTAssertEqual(Money(kurus: 1_250).formatted(currencyCode: "GBP", locale: locale), "£12,50")
        XCTAssertEqual(Money(kurus: -500).formatted(currencyCode: "GBP", locale: locale), "-£5")
        XCTAssertEqual(Money(kurus: 8_050).formattedPlain(locale: locale), "80,50")
    }
}

final class CategoryTests: XCTestCase {
    func testDefaultCategoryIDsAreStableAndUnique() {
        let first = SpendingCategory.defaults.map(\.id)
        let second = SpendingCategory.defaults.map(\.id)
        XCTAssertEqual(first, second)
        XCTAssertEqual(Set(first).count, first.count)
        XCTAssertEqual(UUID.fixed(3), UUID(uuidString: "00000000-0000-4000-8000-000000000003"))
    }
}

final class LocalJSONRepositoryTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PocketTests-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    func testRoundTripsProfileAndMonth() async throws {
        let repository = LocalJSONRepository(root: root)
        let profile = Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000))
        try await repository.save(profile: profile)
        let loaded = try await repository.loadProfile()
        XCTAssertEqual(loaded, profile)

        let expense = Expense(amount: Money(lira: 80), categoryID: SpendingCategory.defaults[2].id, date: Date(timeIntervalSince1970: 1_790_000_000), note: "Kahve")
        try await repository.save(month: MonthData(cycleID: "2026-10", expenses: [expense]))
        let month = try await repository.loadMonth(cycleID: "2026-10")
        XCTAssertEqual(month?.expenses, [expense])
        let ids = try await repository.availableCycleIDs()
        XCTAssertEqual(ids, ["2026-10"])
    }

    func testMissingFilesReturnDefaults() async throws {
        let repository = LocalJSONRepository(root: root)
        let profile = try await repository.loadProfile()
        XCTAssertNil(profile)
        let categories = try await repository.loadCategories()
        XCTAssertEqual(categories, SpendingCategory.defaults)
        let ids = try await repository.availableCycleIDs()
        XCTAssertEqual(ids, [])
    }

    func testDatesAreStoredAsISO8601() async throws {
        let repository = LocalJSONRepository(root: root)
        let expense = Expense(amount: Money(lira: 1), categoryID: SpendingCategory.defaults[0].id, date: Date(timeIntervalSince1970: 0))
        try await repository.save(month: MonthData(cycleID: "1970-01", expenses: [expense]))
        let text = try String(contentsOf: root.appendingPathComponent("months/1970-01.json"), encoding: .utf8)
        XCTAssertTrue(text.contains("\"1970-01-01T00:00:00Z\""), text)
    }
}
