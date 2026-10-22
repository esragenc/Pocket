import XCTest
@testable import PocketCore

final class CurrencyTests: XCTestCase {
    func testFrankfurterPayloadParsesToDecimals() throws {
        let json = #"{"amount":1.0,"base":"GBP","date":"2026-10-09","rates":{"TRY":55.21,"EUR":1.17,"USD":1.33}}"#
        let rates = try FrankfurterRateProvider.parse(Data(json.utf8))
        XCTAssertEqual(rates["TRY"], Decimal(string: "55.21"))
        XCTAssertEqual(rates["EUR"], Decimal(string: "1.17"))
        XCTAssertEqual(rates.count, 3)
    }

    func testStaticProviderFiltersSymbols() async throws {
        let provider = StaticRateProvider(["TRY": 55, "EUR": 1.2, "JPY": 190])
        let rates = try await provider.rates(base: "GBP", symbols: ["TRY", "EUR"])
        XCTAssertEqual(rates, ["TRY": 55, "EUR": 1.2])
    }

    private let converter = CurrencyConverter(baseCode: "GBP", rates: ["TRY": 55, "EUR": 1.2])

    func testConversionBothWaysAndMissingRate() {
        XCTAssertEqual(converter.toBase(Money(lira: 5_500), from: "TRY"), Money(lira: 100), "5.500 ₺ = £100")
        XCTAssertEqual(converter.fromBase(Money(lira: 10), to: "TRY"), Money(lira: 550))
        XCTAssertEqual(converter.toBase(Money(lira: 80), from: nil), Money(lira: 80), "nil = ana birim")
        XCTAssertEqual(converter.toBase(Money(lira: 80), from: "GBP"), Money(lira: 80))
        XCTAssertEqual(converter.toBase(Money(lira: 80), from: "USD"), Money(lira: 80), "Kur yoksa tutar kaybolmaz")
        XCTAssertEqual(converter.toBase(Money(kurus: 100), from: "TRY"), Money(kurus: 2), "1 ₺ ≈ 2 peni, yuvarlanır")
        XCTAssertTrue(converter.hasForeignRates)
        XCTAssertFalse(CurrencyConverter(baseCode: "GBP").hasForeignRates)
    }

    func testProfileTotalsConvertForeignItemsToBase() {
        var profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 3_000))], currencyCode: "GBP", exchangeRates: ["TRY": 50])
        profile.incomes.append(IncomeSource(name: "Kira geliri", amount: Money(lira: 10_000), currencyCode: "TRY"))
        profile.fixedExpenses = [
            FixedExpense(name: "Rent", amount: Money(lira: 1_200), dueDay: 1),
            FixedExpense(name: "Türk telefon", amount: Money(lira: 500), dueDay: 5, isSubscription: true, currencyCode: "TRY")
        ]
        profile.debts = [Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 20_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 4_000), currencyCode: "TRY")]

        XCTAssertEqual(profile.monthlyIncome, Money(lira: 3_200), "3.000 + 10.000/50")
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 1_210), "1.200 + 500/50")
        XCTAssertEqual(profile.debtPaymentsTotal, Money(lira: 80), "Plan 4.000 ₺ / 50")
        XCTAssertEqual(profile.availableForSpending, Money(lira: 1_910))
        XCTAssertEqual(profile.totalDebtInBase, Money(lira: 400))
        XCTAssertEqual(profile.subscriptionsYearlyTotal, Money(lira: 120))

        let decoded = try? JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(decoded, profile)
    }

    func testExpenseKeepsOriginalForeignAmount() throws {
        let expense = Expense(amount: Money(kurus: 145), categoryID: .fixed(3), originalAmount: Money(lira: 80), originalCurrency: "TRY")
        let data = try JSONEncoder().encode(expense)
        let decoded = try JSONDecoder().decode(Expense.self, from: data)
        XCTAssertEqual(decoded.originalAmount, Money(lira: 80))
        XCTAssertEqual(decoded.originalCurrency, "TRY")
        XCTAssertEqual(decoded.amount, Money(kurus: 145))
        XCTAssertEqual(Currency.defaultCode(for: Locale(identifier: "en_GB")), "GBP")
        XCTAssertEqual(Currency.defaultCode(for: Locale(identifier: "tr_TR")), "TRY")
        XCTAssertEqual(Currency.defaultCode(for: Locale(identifier: "ja_JP")), "TRY", "Desteklenmeyen bölgede TRY")
    }

    func testChangingBaseCurrencyKeepsEachRecordInItsOwnCurrency() {
        var profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 3_000))], currencyCode: "GBP", exchangeRates: ["TRY": 50])
        profile.fixedExpenses = [FixedExpense(name: "Kira", amount: Money(lira: 25_000), dueDay: 1, currencyCode: "TRY")]
        profile.debts = [Debt(institution: "Kart", kind: .creditCard, remaining: Money(lira: 2_000), dueDay: 24)]
        profile.savingsFund = SavingsFund(total: Money(lira: 9_000), startCycleID: "2026-10", plannedMonths: 6)
        let rebased = profile.changingBaseCurrency(to: "TRY")
        XCTAssertEqual(rebased.currencyCode, "TRY")
        XCTAssertEqual(rebased.incomes[0].currencyCode, "GBP", "Sterlin maaş sterlin kalır")
        XCTAssertNil(rebased.fixedExpenses[0].currencyCode, "Zaten TL olan kira yeni ana birimde: nil'e sadeleşir")
        XCTAssertEqual(rebased.debts[0].currencyCode, "GBP")
        XCTAssertEqual(rebased.savingsFund?.currencyCode, "GBP")
        XCTAssertTrue(rebased.exchangeRates.isEmpty)
        XCTAssertTrue(rebased.usesForeignCurrency)
    }

    func testParserFollowsLocaleSeparators() {
        let turkish = Locale(identifier: "tr_TR")
        let british = Locale(identifier: "en_GB")
        XCTAssertEqual(MoneyParser.parse("12.000,50", locale: turkish), Money(kurus: 1_200_050))
        XCTAssertEqual(MoneyParser.parse("12,000.50", locale: british), Money(kurus: 1_200_050))
        XCTAssertEqual(MoneyParser.parse("80.5", locale: british), Money(kurus: 8_050), "İngiliz klavyesinde nokta ondalıktır")
        XCTAssertEqual(MoneyParser.parse("80,5", locale: british), Money(kurus: 8_050), "Virgül her dilde ondalık kabul edilir")
        XCTAssertEqual(MoneyParser.parse("80,5", locale: turkish), Money(kurus: 8_050))
    }

    func testInputFormatterGroupsThousandsWhileTyping() {
        let turkish = Locale(identifier: "tr_TR")
        let british = Locale(identifier: "en_GB")
        XCTAssertEqual(MoneyInputFormatter.format("12000", locale: turkish), "12.000")
        XCTAssertEqual(MoneyInputFormatter.format("1200000", locale: turkish), "1.200.000")
        XCTAssertEqual(MoneyInputFormatter.format("12000,", locale: turkish), "12.000,", "Yazılmakta olan virgül korunur")
        XCTAssertEqual(MoneyInputFormatter.format("12000,5", locale: turkish), "12.000,5")
        XCTAssertEqual(MoneyInputFormatter.format("12.000,50", locale: turkish), "12.000,50", "Biçimlenmiş metin tekrar biçimlenince değişmez")
        XCTAssertEqual(MoneyInputFormatter.format("12000.5", locale: british), "12,000.5")
        XCTAssertEqual(MoneyInputFormatter.format("", locale: turkish), "")
        XCTAssertEqual(MoneyInputFormatter.format("0", locale: turkish), "0")
        XCTAssertEqual(MoneyParser.parse(MoneyInputFormatter.format("987654", locale: turkish), locale: turkish), Money(lira: 987_654))
    }
}
