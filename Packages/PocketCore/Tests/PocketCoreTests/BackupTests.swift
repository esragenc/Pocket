import XCTest
@testable import PocketCore

final class BackupTests: XCTestCase {
    func testExportRestoreRoundTrip() async throws {
        let source = InMemoryRepository(
            profile: Profile(salaryDay: 1, monthlyIncome: Money(lira: 60_000)),
            templates: [QuickTemplate(title: "Kahve", amount: Money(lira: 80), categoryID: .fixed(3), sortOrder: 0)],
            months: [MonthData(cycleID: "2026-10", expenses: [Expense(amount: Money(lira: 80), categoryID: .fixed(3), date: Date(timeIntervalSince1970: 1_790_000_000))])]
        )
        let bundle = try await BackupService.export(from: source)
        let data = try BackupService.encode(bundle)
        let decoded = try BackupService.decode(data)
        XCTAssertEqual(decoded.months.count, 1)
        XCTAssertEqual(decoded.templates.first?.title, "Kahve")

        let target = InMemoryRepository(profile: Profile(salaryDay: 15, monthlyIncome: Money(lira: 1)), months: [MonthData(cycleID: "2025-01")])
        try await BackupService.restore(decoded, into: target)
        let restoredProfile = try await target.loadProfile()
        XCTAssertEqual(restoredProfile?.salaryDay, 1)
        let ids = try await target.availableCycleIDs()
        XCTAssertEqual(ids, ["2026-10"], "Eski veri silinir, paket yazılır")
    }

    func testCSVUsesSemicolonAndTurkishDecimals() {
        var market = SpendingCategory.defaults[0]
        market.sharing = SharingRule(myPercent: 50)
        let expenses = [
            Expense(amount: Money(kurus: 10_050), categoryID: market.id, date: Date(timeIntervalSince1970: 0), note: "süt; ekmek"),
            Expense(amount: Money(lira: 80), categoryID: .fixed(3), date: Date(timeIntervalSince1970: 60), paidBy: .other)
        ]
        let csv = CSVExporter.expenses([MonthData(cycleID: "1970-01", expenses: expenses)], categories: [market, SpendingCategory.defaults[2]])
        let lines = csv.split(separator: "\n")
        XCTAssertEqual(lines[0], "tarih;ay;kategori;not;fis_tutari;benim_payim;odeyen")
        XCTAssertEqual(lines[1], "1970-01-01T00:00:00Z;1970-01;Market;\"süt; ekmek\";100,5;50,25;ben")
        XCTAssertEqual(lines[2], "1970-01-01T00:01:00Z;1970-01;Kahve;;80;80;o")
    }
}
