import XCTest
@testable import PocketCore

// NOT: XCTest, Jest'in karşılığı. `@testable import` ile paketin `internal` üyelerine de erişiriz.
// Her test fonksiyonu `test` ile başlar; `XCTAssertEqual` → `expect(x).toBe(y)`.
final class SalaryCycleTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testCycleStartsOnSalaryDayOfSameMonthWhenDateIsAfterIt() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 10, 9))
        XCTAssertEqual(cycle.id, "2026-10")
        XCTAssertEqual(cycle.start, date(2026, 10, 1, hour: 0))
        XCTAssertEqual(cycle.end, date(2026, 11, 1, hour: 0))
        XCTAssertEqual(cycle.dayCount(calendar: calendar), 31)
    }

    func testCycleFallsBackToPreviousMonthWhenDateIsBeforeSalaryDay() {
        let cycle = SalaryCycle(salaryDay: 15, calendar: calendar).cycle(containing: date(2026, 10, 9))
        XCTAssertEqual(cycle.id, "2026-09")
        XCTAssertEqual(cycle.start, date(2026, 9, 15, hour: 0))
        XCTAssertEqual(cycle.end, date(2026, 10, 15, hour: 0))
    }

    func testSalaryDay31ClampsToLastDayOfShortMonth() {
        let cycle = SalaryCycle(salaryDay: 31, calendar: calendar).cycle(containing: date(2026, 2, 10))
        XCTAssertEqual(cycle.start, date(2026, 1, 31, hour: 0))
        XCTAssertEqual(cycle.end, date(2026, 2, 28, hour: 0))
    }

    func testDaysRemainingIncludesToday() {
        let cycle = SalaryCycle(salaryDay: 1, calendar: calendar).cycle(containing: date(2026, 10, 30))
        XCTAssertEqual(cycle.daysRemaining(from: date(2026, 10, 30), calendar: calendar), 2)
        XCTAssertEqual(cycle.daysRemaining(from: date(2026, 10, 31, hour: 23), calendar: calendar), 1)
        XCTAssertEqual(cycle.dayIndex(of: date(2026, 10, 9), calendar: calendar), 9)
    }

    func testPreviousCycle() {
        let salary = SalaryCycle(salaryDay: 1, calendar: calendar)
        let current = salary.cycle(containing: date(2026, 10, 9))
        XCTAssertEqual(salary.previousCycle(before: current).id, "2026-09")
    }
}
