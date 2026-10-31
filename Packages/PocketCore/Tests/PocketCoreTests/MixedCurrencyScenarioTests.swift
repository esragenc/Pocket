import XCTest
@testable import PocketCore

/// Örnek senaryo: maaş 90.000 ₺, sabit giderler 1.200 £, borçlar ₺, harcamalar £.
/// Her tutar girişi, silme ve çevirme adımı burada sayıyla doğrulanır.
final class MixedCurrencyScenarioTests: XCTestCase {
    private let turkish = Locale(identifier: "tr_TR")
    private let british = Locale(identifier: "en_GB")
    /// 1 £ = 66,49 ₺ → ana birim ₺ iken rates["GBP"] = 1/66,49.
    private let poundRate = Decimal(1) / Decimal(string: "66.49")!

    private var profile: Profile {
        var profile = Profile(
            salaryDay: 1,
            incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 90_000))],
            fixedExpenses: [FixedExpense(name: "Sabit giderler", amount: Money(lira: 1_200), dueDay: 1, currencyCode: "GBP")],
            currencyCode: "TRY",
            exchangeRates: ["GBP": poundRate]
        )
        profile.debts = [
            Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 25_000), dueDay: 24, monthlyRatePercent: 3.75, monthlyPayment: Money(lira: 5_000)),
            Debt(institution: "Yapı Kredi", kind: .loan, remaining: Money(lira: 60_000), dueDay: 10, monthlyRatePercent: 3.2, monthlyPayment: Money(lira: 4_000), remainingInstallments: 15)
        ]
        return profile
    }

    // MARK: - Tuş takımı: yaz, sil, tekrar yaz

    /// Alana yazma/silmeyi taklit eder; `MoneyField` her tuşta metni biçimler.
    private func type(_ keys: String, into text: String = "", locale: Locale) -> String {
        keys.reduce(text) { text, key in
            let raw = key == "⌫" ? String(text.dropLast()) : text + String(key)
            return MoneyInputFormatter.format(raw, locale: locale)
        }
    }

    func testTypeNinetyThousandDeleteAndRetypeInBothLocales() {
        for locale in [turkish, british] {
            let typed = type("90000", locale: locale)
            XCTAssertEqual(MoneyParser.parse(typed, locale: locale), Money(lira: 90_000), locale.identifier)
            XCTAssertEqual(MoneyParser.parse(type("⌫", into: typed, locale: locale), locale: locale), Money(lira: 9_000), locale.identifier)
            XCTAssertEqual(MoneyParser.parse(type("⌫⌫", into: typed, locale: locale), locale: locale), Money(lira: 900), locale.identifier)
            XCTAssertEqual(MoneyParser.parse(type("⌫⌫00", into: typed, locale: locale), locale: locale), Money(lira: 90_000), "Sil-sil-yaz-yaz aynı sayıya döner · \(locale.identifier)")
            XCTAssertEqual(MoneyParser.parse(type("⌫5", into: typed, locale: locale), locale: locale), Money(lira: 90_005), locale.identifier)
        }
    }

    /// Her rakam tuşu tam bir rakam ekler, her silme tam bir rakam siler; ayırıcı yüzünden tuş yutulmaz.
    func testEveryKeystrokeChangesExactlyOneDigit() {
        let sequences = ["90000⌫⌫00", "1200⌫⌫⌫⌫1200", "123456789⌫⌫⌫⌫⌫⌫⌫⌫⌫", "1000000⌫1", "999⌫999⌫⌫⌫", "50⌫⌫⌫⌫5", "100000⌫⌫⌫⌫⌫⌫"]
        for locale in [turkish, british] {
            for sequence in sequences {
                var text = ""
                var expected = ""
                for key in sequence {
                    text = type(String(key), into: text, locale: locale)
                    expected = key == "⌫" ? String(expected.dropLast()) : expected + String(key)
                    let expectedDigits = String(expected.drop { $0 == "0" })
                    let actualDigits = String(text.filter(\.isNumber).drop { $0 == "0" })
                    XCTAssertEqual(actualDigits, expectedDigits, "\(locale.identifier) '\(sequence)' → '\(text)'")
                }
            }
        }
    }

    func testDecimalTypingAndDeletingInBothLocales() {
        XCTAssertEqual(type("1250,75", locale: turkish), "1.250,75")
        XCTAssertEqual(type("1250,75⌫⌫", locale: turkish), "1.250,")
        XCTAssertEqual(type("1250,75⌫⌫⌫", locale: turkish), "1.250")
        XCTAssertEqual(type("1250,75⌫⌫⌫⌫0", locale: turkish), "1.250")
        XCTAssertEqual(type("1250.75", locale: british), "1,250.75")
        XCTAssertEqual(type("1250.75⌫⌫⌫", locale: british), "1,250")
        XCTAssertEqual(type("1250.75⌫⌫⌫⌫0", locale: british), "1,250")
        // Türk klavyesiyle İngiliz bölge: virgül ondalık olur, silince de ondalık kalır.
        XCTAssertEqual(type("80,5⌫", locale: british), "80.")
        XCTAssertEqual(type("80,5⌫⌫", locale: british), "80")
    }

    /// Düzenleme ekranları alanı kayıtlı tutarla açar; bu metin tekrar okununca aynı tutar çıkmalı.
    func testEditFieldRoundTripsStoredAmounts() {
        let amounts = [Money(lira: 90_000), Money(lira: 1_200), Money(kurus: 125_075), Money(kurus: 50), Money(lira: 7), Money(kurus: 1_000_000_05)]
        for locale in [turkish, british] {
            for amount in amounts {
                let text = amount.inputText(locale: locale)
                XCTAssertEqual(MoneyParser.parse(text, locale: locale), amount, "\(locale.identifier) \(text)")
                XCTAssertEqual(MoneyParser.parse(MoneyInputFormatter.format(text, locale: locale), locale: locale), amount, "biçimlenince de aynı · \(locale.identifier)")
                // Alandan bir rakam silip geri yazmak tutarı bozmaz.
                let edited = type("⌫", into: MoneyInputFormatter.format(text, locale: locale), locale: locale)
                XCTAssertNotNil(MoneyParser.parse(edited.isEmpty ? "0" : edited, locale: locale), "\(locale.identifier) '\(edited)'")
            }
        }
    }

    // MARK: - Bütçe: ₺ maaş, £ gider, ₺ borç

    func testSalaryMinusPoundFixedMinusLiraDebts() {
        let profile = profile
        XCTAssertEqual(profile.monthlyIncome, Money(lira: 90_000))
        XCTAssertEqual(profile.fixedExpensesTotal, Money(kurus: 7_978_800), "1.200 £ × 66,49 = 79.788 ₺")
        XCTAssertEqual(profile.debtPaymentsTotal, Money(lira: 9_000), "Kart planı 5.000 + kredi taksidi 4.000")
        XCTAssertEqual(profile.availableForSpending, Money(kurus: 121_200), "90.000 − 79.788 − 9.000 = 1.212 ₺")
        XCTAssertEqual(profile.totalDebtInBase, Money(lira: 85_000))
        XCTAssertTrue(profile.usesForeignCurrency)
    }

    func testPoundExpensesLandInLiraBudgetAndKeepReceiptAmount() {
        let profile = profile
        let converter = profile.converter
        let coffee = converter.toBase(Money(kurus: 450), from: "GBP")
        XCTAssertEqual(coffee, Money(kurus: 29_921), "£4,50 = 299,21 ₺")
        let groceries = converter.toBase(Money(lira: 62), from: "GBP")
        XCTAssertEqual(groceries, Money(kurus: 412_238), "£62 = 4.122,38 ₺")
        let expenses = [
            Expense(amount: coffee, categoryID: .fixed(1), originalAmount: Money(kurus: 450), originalCurrency: "GBP"),
            Expense(amount: groceries, categoryID: .fixed(2), originalAmount: Money(lira: 62), originalCurrency: "GBP"),
            Expense(amount: Money(lira: 150), categoryID: .fixed(3))
        ]
        let cycle = SalaryCycle(salaryDay: 1).cycle(containing: .now)
        let summary = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: .now)
        XCTAssertEqual(summary.spent, Money(kurus: 29_921 + 412_238 + 15_000))
        XCTAssertEqual(summary.remaining, Money(kurus: 121_200 - 457_159), "Harcama harcanabiliri aşınca kalan eksiye düşer, kaybolmaz")
        XCTAssertTrue(summary.isOverBudget)
        XCTAssertEqual(expenses[0].originalAmount, Money(kurus: 450), "Fişteki £ tutar korunur")
    }

    func testRoundTripConversionStaysWithinOneKurus() {
        let converter = profile.converter
        for pounds in [1, 7, 450, 1_200, 99_999] {
            let lira = converter.toBase(Money(kurus: pounds), from: "GBP")
            let back = converter.fromBase(lira, to: "GBP")
            XCTAssertLessThanOrEqual(abs(back.kurus - pounds), 1, "£\(pounds) → ₺ → £ bir peniden fazla sapmaz")
        }
    }

    func testPayingLiraDebtReducesBudgetByPaidAmountNotPlan() {
        var profile = profile
        let cycleID = SalaryCycle(salaryDay: 1).cycle(containing: .now).id
        profile.debts[0].recordPayment(Money(lira: 7_500))
        let active = profile.active(in: cycleID)
        XCTAssertEqual(active.debts[0].paidThisCycle, Money(lira: 7_500))
        XCTAssertEqual(active.debts[0].budgetDeduction, Money(lira: 7_500), "Ödenen plandan büyükse ödenen düşer")
        XCTAssertEqual(active.debtPaymentsTotal, Money(lira: 11_500))
        XCTAssertEqual(active.debts[0].remaining, Money(lira: 17_500))
    }

    // MARK: - Ana birim değişimi ve eksik kur

    func testChangingBaseToPoundsKeepsAmountsAndDerivesRates() {
        let rebased = profile.changingBaseCurrency(to: "GBP")
        XCTAssertEqual(rebased.incomes[0].currencyCode, "TRY", "Maaş lira kalır")
        XCTAssertEqual(rebased.incomes[0].amount, Money(lira: 90_000), "Tutar değişmez")
        XCTAssertNil(rebased.fixedExpenses[0].currencyCode, "Sterlin gider yeni ana birimde")
        XCTAssertEqual(rebased.fixedExpenses[0].amount, Money(lira: 1_200))
        XCTAssertEqual(rebased.debts[0].currencyCode, "TRY")
        // Kur tablosu silinmez, ters çevrilir: 1 £ = 66,49 ₺.
        let lira = try? XCTUnwrap(rebased.exchangeRates["TRY"])
        XCTAssertEqual(lira.map { NSDecimalNumber(decimal: $0).doubleValue } ?? 0, 66.49, accuracy: 0.0001)
        XCTAssertEqual(rebased.monthlyIncome, Money(kurus: 135_359), "90.000 ₺ / 66,49 = £1.353,59")
        XCTAssertEqual(rebased.fixedExpensesTotal, Money(lira: 1_200))
        XCTAssertEqual(rebased.availableForSpending, Money(kurus: 135_359 - 120_000 - 13_536), "Borç planı 9.000 ₺ = £135,36")
    }

    func testChangingBaseTwiceReturnsToStart() {
        let back = profile.changingBaseCurrency(to: "GBP").changingBaseCurrency(to: "TRY")
        XCTAssertEqual(back.currencyCode, "TRY")
        XCTAssertNil(back.incomes[0].currencyCode)
        XCTAssertEqual(back.fixedExpenses[0].currencyCode, "GBP")
        XCTAssertNil(back.debts[0].currencyCode)
        XCTAssertEqual(back.availableForSpending, profile.availableForSpending, "Gidip gelince bütçe aynı")
    }

    func testMissingRateIsReportedInsteadOfCountingOneToOne() {
        var profile = profile
        profile.exchangeRates = [:]
        XCTAssertEqual(profile.missingRateCurrencies, ["GBP"])
        XCTAssertFalse(profile.hasAllRates)
        XCTAssertTrue(self.profile.hasAllRates)
        var liraOnly = profile
        liraOnly.fixedExpenses[0].currencyCode = nil
        XCTAssertTrue(liraOnly.missingRateCurrencies.isEmpty, "Yabancı kayıt yoksa eksik kur da yok")
    }

    func testInstallmentsSplitWithoutLosingKurus() {
        let total = Money(kurus: 100_000)
        let parts = total.split(into: 3)
        XCTAssertEqual(parts.sum(), total)
        XCTAssertEqual(parts.map(\.kurus), [33_334, 33_333, 33_333])
    }
}

final class MidCycleDebtTests: XCTestCase {
    private let converter = CurrencyConverter(baseCode: "TRY", rates: ["GBP": Decimal(1) / Decimal(string: "66.49")!])

    func testDebtAddedMidCycleGetsStartBalance() {
        var month = MonthData(cycleID: "2026-10", debtAtStart: .zero)
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 25_000), dueDay: 24)
        month.registerNewDebt(card, converter: converter)
        XCTAssertEqual(month.debtBalancesAtStart[card.id.uuidString], Money(lira: 25_000))
        XCTAssertEqual(month.debtAtStart, Money(lira: 25_000))
        month.registerNewDebt(card, converter: converter)
        XCTAssertEqual(month.debtAtStart, Money(lira: 25_000), "İkinci kayıt toplamı şişirmez")
    }

    func testForeignDebtAddedMidCycleIsConvertedToBase() {
        var month = MonthData(cycleID: "2026-10", debtAtStart: Money(lira: 10_000))
        let loan = Debt(institution: "Monzo", kind: .loan, remaining: Money(lira: 100), dueDay: 5, currencyCode: "GBP")
        month.registerNewDebt(loan, converter: converter)
        XCTAssertEqual(month.debtBalancesAtStart[loan.id.uuidString], Money(lira: 100), "Kendi biriminde saklanır")
        XCTAssertEqual(month.debtAtStart, Money(lira: 10_000) + Money(kurus: 664_900), "Toplama ₺ karşılığı eklenir")
    }

    func testDeletingDebtRemovesItsShareFromStart() {
        var month = MonthData(cycleID: "2026-10")
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 25_000), dueDay: 24)
        month.registerNewDebt(card, converter: converter)
        month.unregisterDebt(card, converter: converter)
        XCTAssertNil(month.debtBalancesAtStart[card.id.uuidString])
        XCTAssertEqual(month.debtAtStart, .zero)
        month.unregisterDebt(card, converter: converter)
        XCTAssertEqual(month.debtAtStart, .zero, "Bilinmeyen borç için değişmez")
    }
}

final class DeletionTests: XCTestCase {
    func testDeletingCardKeepsLinkedFixedExpensesInBudget() {
        let card = Debt(institution: "Garanti", kind: .creditCard, remaining: Money(lira: 25_000), dueDay: 24, monthlyPayment: Money(lira: 5_000))
        var profile = Profile(
            salaryDay: 1,
            incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 90_000))],
            fixedExpenses: [
                FixedExpense(name: "Kira", amount: Money(lira: 30_000), dueDay: 1),
                FixedExpense(name: "Netflix", amount: Money(lira: 300), dueDay: 10, isSubscription: true, chargedToDebtID: card.id)
            ],
            debts: [card]
        )
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 30_000), "Karta bağlı gider kartın ödemesi içinde")
        XCTAssertEqual(profile.recurringCharges(for: card), Money(lira: 300))

        profile.removeDebt(id: card.id)
        XCTAssertTrue(profile.debts.isEmpty)
        XCTAssertNil(profile.fixedExpenses[1].chargedToDebtID, "Bağ kopar")
        XCTAssertEqual(profile.fixedExpensesTotal, Money(lira: 30_300), "Netflix bütçeden kaybolmaz")
        XCTAssertEqual(profile.availableForSpending, Money(lira: 59_700))
    }

    func testDeletingExpenseRestoresBudget() {
        let profile = Profile(salaryDay: 1, incomes: [IncomeSource(name: "Maaş", amount: Money(lira: 90_000))])
        let cycle = SalaryCycle(salaryDay: 1).cycle(containing: .now)
        var expenses = [Expense(amount: Money(lira: 500), categoryID: .fixed(1)), Expense(amount: Money(lira: 250), categoryID: .fixed(2))]
        let before = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: .now)
        XCTAssertEqual(before.spent, Money(lira: 750))
        expenses.removeFirst()
        let after = BudgetEngine.summary(profile: profile, expenses: expenses, cycle: cycle, today: .now)
        XCTAssertEqual(after.spent, Money(lira: 250))
        XCTAssertEqual(after.remaining - before.remaining, Money(lira: 500))
    }

    func testEraseAllRemovesEveryFile() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pocket-erase-\(UUID().uuidString)")
        let repository = LocalJSONRepository(root: root)
        try await repository.save(profile: Profile(salaryDay: 1, incomes: []))
        try await repository.save(month: MonthData(cycleID: "2026-10", expenses: [Expense(amount: Money(lira: 10), categoryID: .fixed(1))]))
        let saved = try await repository.loadProfile()
        XCTAssertNotNil(saved)
        try await repository.eraseAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        let reloaded = try await repository.loadProfile()
        XCTAssertNil(reloaded, "Silinince ilk açılışa döner")
        let month = try await repository.loadMonth(cycleID: "2026-10")
        XCTAssertNil(month)
    }
}
