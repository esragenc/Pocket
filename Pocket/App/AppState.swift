import Foundation
import Observation
import PocketCore

/// Uygulamanın tek doğruluk kaynağı. Ekranlar sadece bunu okur ve bunun fonksiyonlarını çağırır.
///
/// NOT: `@Observable` (iOS 17) sınıfın her property'sini otomatik izlenebilir yapar: bir view
/// `appState.summary` okuduysa, sadece `summary` değişince yeniden çizilir. Zustand/MobX'in
/// derleyici destekli hali. `@MainActor` ise tüm üyelerin ana iş parçacığında kullanılmasını
/// garanti eder; UI durumu için doğru yer burası.
@MainActor
@Observable
final class AppState {
    enum Phase: Equatable {
        case loading
        case onboarding
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var profile: Profile?
    private(set) var categories: [SpendingCategory] = []
    private(set) var templates: [QuickTemplate] = []
    private(set) var month: MonthData?
    private(set) var cycle: Cycle?
    /// Her kayıtta artar; haptic ve animasyon tetikleyicisi olarak kullanılır.
    private(set) var saveCount = 0
    /// Widget, Siri ya da Control Center "harcama ekle" dediğinde ana ekran bunu okuyup sheet açar.
    var pendingAddExpense: AddExpensePrefill?

    private let repository: any PocketRepository
    private let notifications: NotificationScheduling
    private let rateProvider: any ExchangeRateProvider
    private let calendar: Calendar
    private(set) var isRefreshingRates = false
    private(set) var ratesError: String?

    init(repository: any PocketRepository, notifications: NotificationScheduling = NoopNotificationScheduler(), rateProvider: any ExchangeRateProvider = StaticRateProvider([:]), calendar: Calendar = .current) {
        self.repository = repository
        self.notifications = notifications
        self.rateProvider = rateProvider
        self.calendar = calendar
    }

    // MARK: - Türetilmiş değerler

    /// Bu döngüde geçerli gelir ve giderlerle sınırlı profil. Bütçe hesabı yapan her yer bunu kullanır;
    /// `profile` ise düzenleme ekranları için tam liste.
    var activeProfile: Profile? {
        guard let profile, let cycle else { return profile }
        return profile.active(in: cycle.id, calendar: calendar)
    }

    /// Döngü başındaki borç bakiyesi; yoksa (eski ay dosyası) şimdiki bakiye.
    func debtBalanceAtCycleStart(for debtID: Debt.ID) -> Money? {
        month?.debtBalancesAtStart[debtID.uuidString]
    }

    /// Döngü başındaki toplam borç, ana birimde.
    var debtTotalAtCycleStart: Money {
        month?.debtAtStart ?? (activeProfile?.totalDebtInBase ?? .zero)
    }

    var summary: BudgetSummary? {
        guard let profile = activeProfile, let cycle else { return nil }
        return BudgetEngine.summary(profile: profile, plan: plan, expenses: expenses, categories: categories, cycle: cycle, today: .now, calendar: calendar)
    }

    /// Bu döngünün planı; onaylanmamışsa profildeki şablon kullanılır, uygulama yine çalışır.
    var plan: SpendingPlan? {
        if let plan = month?.plan { return plan }
        guard let profile else { return nil }
        return SpendingPlan(envelopes: profile.envelopeTemplate)
    }

    /// Maaş günü ritüeli bu döngü için yapılmadıysa ana ekran hatırlatır.
    var needsPlanConfirmation: Bool {
        guard phase == .ready, month != nil else { return false }
        return !(month?.plan?.isConfirmed ?? false)
    }

    var envelopeStatuses: [EnvelopeStatus] {
        guard let profile = activeProfile, let plan, let cycle else { return [] }
        let afterExtras = profile.availableForSpending - plan.extrasTotal
        return EnvelopeAllocator.statuses(
            plan: plan,
            available: afterExtras,
            expenses: expenses,
            categories: categories,
            today: .now,
            daysRemaining: cycle.daysRemaining(from: .now, calendar: calendar),
            calendar: calendar
        )
    }

    var expenses: [Expense] {
        month?.expenses ?? []
    }

    /// Yeniden eskiye sıralı harcamalar; liste bu sırayı gösterir.
    var recentExpenses: [Expense] {
        expenses.sorted { $0.date > $1.date }
    }

    var spendByCategory: [CategorySpend] {
        BudgetEngine.spendByCategory(expenses, categories: categories)
    }

    /// Hedefi olan kategorilerin bu döngüdeki durumu.
    var targetStatuses: [TargetStatus] {
        guard let cycle else { return [] }
        return BudgetEngine.targetStatuses(categories: categories, expenses: expenses, cycleID: cycle.id)
    }

    /// Ortak bakiye: + karşı taraf bana borçlu, − ben ona.
    var settlementBalance: Money {
        BudgetEngine.settlementBalance(expenses: expenses, categories: categories, settled: month?.settledBalance ?? .zero)
    }

    var hasSharedCategories: Bool { categories.contains { $0.sharing != nil } }

    /// Borçlar, seçili stratejiye göre sıralı.
    var orderedDebts: [Debt] {
        guard let profile else { return [] }
        return DebtPlanner.order(profile.debts, by: profile.payoffStrategy)
    }

    var debtFreeDate: Date? {
        guard let profile, !profile.activeDebts.isEmpty else { return nil }
        return DebtSimulator.debtFreeDate(for: profile.debts, calendar: calendar)
    }

    var advice: [BudgetAdvice] {
        guard let profile = activeProfile else { return [] }
        return BudgetEngine.advice(profile: profile, plan: plan)
    }

    /// Bu döngünün ödeme takvimi, vade sırasıyla.
    var payments: [PaymentDue] {
        guard let profile = activeProfile, let cycle else { return [] }
        return PaymentSchedule.payments(for: profile.unlinkedFixedExpenses, debts: profile.debtsForBudget, in: cycle, paidIDs: month?.paidFixedExpenseIDs ?? [], calendar: calendar)
    }

    /// Borçlar sekmesi: strateji sırasında bakiyeli borçlar, sonra bakiyesi sıfır kartlar; hepsi karta bağlı giderlerle.
    var listedDebts: [Debt] {
        guard let profile = activeProfile else { return [] }
        let ordered = DebtPlanner.order(profile.debtsForBudget, by: profile.payoffStrategy)
        let zeroCards = profile.listedDebts.filter { $0.remaining.isZero }
        return ordered + zeroCards
    }

    var creditCards: [Debt] {
        profile?.debts.filter { $0.isActive && $0.kind == .creditCard } ?? []
    }

    /// Bu döngüde karta işlenen harcamaların toplamı (bütçeye düşen paylarla); ekstreyle karşılaştırmak için.
    func cardExpensesThisCycle(for debtID: Debt.ID) -> Money {
        expenses.filter { $0.chargedToDebtID == debtID }.map { $0.budgetAmount(in: categories) }.sum()
    }

    var unpaidPayments: [PaymentDue] { payments.filter { !$0.isPaid } }

    func category(for id: SpendingCategory.ID) -> SpendingCategory? {
        categories.first { $0.id == id }
    }

    var currencyCode: String { profile?.currencyCode ?? Currency.defaultCode() }

    /// Birikim planının bu döngüdeki durumu; plan yoksa nil.
    var runway: RunwayStatus? {
        guard let fund = profile?.savingsFund, let cycle else { return nil }
        return RunwayPlanner.status(of: fund, currentCycleID: cycle.id, currentCycleStart: cycle.start, calendar: calendar)
    }

    // MARK: - İleriye bakış

    /// Projeksiyonun başlangıç nakdi: birikim planının kalanı, ana birimde. Plan yoksa sıfır.
    var startingCash: Money {
        guard let fund = profile?.savingsFund, let runway else { return .zero }
        return converter.toBase(runway.remaining, from: fund.currencyCode)
    }

    /// Projeksiyon için varsayılan aylık harcama: bu ayın harcanabiliri (taban dahil), eksiyse sıfır.
    var defaultProjectionSpending: Money {
        max(summary?.available ?? .zero, .zero)
    }

    func projection(startingCash: Money, monthlySpending: Money, months: Int) -> CashProjection? {
        guard let profile, let cycle else { return nil }
        return CashProjector.project(profile: profile, startingCash: startingCash, monthlySpending: monthlySpending, from: cycle, months: months, calendar: calendar)
    }

    func maximumSpending(startingCash: Money, floor: Money, months: Int) -> Money? {
        guard let profile, let cycle else { return nil }
        return CashProjector.maximumMonthlySpending(profile: profile, startingCash: startingCash, floor: floor, from: cycle, months: months, calendar: calendar)
    }

    /// Bugünden itibaren `count` döngü; dönem seçicilerde ay listesi olarak kullanılır.
    func upcomingCycles(_ count: Int) -> [Cycle] {
        let salary = SalaryCycle(salaryDay: profile?.salaryDay ?? 1, calendar: calendar)
        var cycles = [cycle ?? salary.cycle(containing: .now)]
        while cycles.count < count, let last = cycles.last { cycles.append(salary.nextCycle(after: last)) }
        return cycles
    }

    /// "2027-02" → o döngünün başlangıç tarihi; etiket üretmek için.
    func cycleStart(for cycleID: String) -> Date? {
        guard let anchor = Self.anchorDate(for: cycleID, calendar: calendar) else { return nil }
        return SalaryCycle(salaryDay: profile?.salaryDay ?? 1, calendar: calendar).cycle(containing: anchor).start
    }

    func setOverdraftLimit(_ amount: Money) async { await mutateProfile { $0.overdraftLimit = amount } }
    func setMinimumMonthlySpending(_ amount: Money) async { await mutateProfile { $0.minimumMonthlySpending = amount } }

    /// Açık döngünün kimliği; yeni birikim planı buradan başlar.
    var currentCycleID: String {
        cycle?.id ?? SalaryCycle(salaryDay: profile?.salaryDay ?? 1, calendar: calendar).cycle(containing: .now).id
    }
    var converter: CurrencyConverter { profile?.converter ?? CurrencyConverter(baseCode: currencyCode) }

    // MARK: - Yükleme

    func load() async {
        do {
            categories = try await repository.loadCategories()
            templates = try await repository.loadTemplates()
            profile = try await repository.loadProfile()
            guard let profile else {
                phase = .onboarding
                return
            }
            try await openCurrentCycle(for: profile)
            phase = .ready
            await rescheduleNotifications()
            await refreshExchangeRatesIfStale()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // MARK: - Kurlar

    /// Kurlar 12 saatten eskiyse ve otomatik güncelleme açıksa internetten çeker.
    func refreshExchangeRatesIfStale() async {
        guard let profile, profile.autoUpdateRates else { return }
        if let updated = profile.ratesUpdatedAt, Date.now.timeIntervalSince(updated) < 12 * 3600 { return }
        await refreshExchangeRates()
    }

    /// Kurları hemen çeker; başarısızsa eski kurlar kalır, hata metni ayarlarda görünür.
    func refreshExchangeRates() async {
        guard let profile else { return }
        isRefreshingRates = true
        defer { isRefreshingRates = false }
        do {
            let symbols = Currency.supported.filter { $0 != profile.currencyCode }
            let rates = try await rateProvider.rates(base: profile.currencyCode, symbols: symbols)
            guard !rates.isEmpty else { return }
            ratesError = nil
            await mutateProfile { current in
                for (code, rate) in rates { current.exchangeRates[code] = rate }
                current.ratesUpdatedAt = .now
            }
        } catch {
            ratesError = error.localizedDescription
        }
    }

    /// İlk açılış için: henüz profil yokken seçilen ana birime göre kurları çeker. Hata olursa boş döner,
    /// onboarding kurları sonraya bırakır.
    func previewRates(base: String) async -> [String: Decimal] {
        let symbols = Currency.supported.filter { $0 != base }
        return (try? await rateProvider.rates(base: base, symbols: symbols)) ?? [:]
    }

    func setAutoUpdateRates(_ enabled: Bool) async {
        await mutateProfile { $0.autoUpdateRates = enabled }
        if enabled { await refreshExchangeRates() }
    }

    /// Bugünü kapsayan döngüyü açar; dosya yoksa boş oluşturur. Uygulama öne gelince de çağrılır,
    /// böylece maaş günü geçtiyse yeni ay otomatik başlar.
    func openCurrentCycle(for profile: Profile) async throws {
        let salary = SalaryCycle(salaryDay: profile.salaryDay, calendar: calendar)
        let current = salary.cycle(containing: .now)
        if cycle?.id == current.id, month != nil { return }
        try await closePreviousCycleIfNeeded(before: current, profile: profile, salary: salary)
        cycle = current
        var opened = try await repository.loadMonth(cycleID: current.id) ?? MonthData(cycleID: current.id)
        // NOT: Döngü ilk açıldığında borç toplamını not ederiz; rapor "borçta ne kadar yol alındı" der.
        if opened.debtAtStart == nil || opened.debtBalancesAtStart.isEmpty {
            opened.debtAtStart = profile.totalDebtInBase
            opened.debtBalancesAtStart = Dictionary(uniqueKeysWithValues: profile.activeDebts.map { ($0.id.uuidString, $0.remaining) })
            try await repository.save(month: opened)
        }
        month = opened
    }

    /// Önceki döngünün dosyası varsa ve raporu yoksa kapanış raporunu üretip kaydeder.
    private func closePreviousCycleIfNeeded(before current: Cycle, profile: Profile, salary: SalaryCycle) async throws {
        let previous = salary.previousCycle(before: current)
        guard var previousMonth = try await repository.loadMonth(cycleID: previous.id), previousMonth.report == nil else { return }
        let older = try await repository.loadMonth(cycleID: salary.previousCycle(before: previous).id)
        previousMonth.report = ReportBuilder.build(cycle: previous, profile: profile, month: previousMonth, categories: categories, previousMonth: older, debtAtStart: previousMonth.debtAtStart, calendar: calendar)
        try await repository.save(month: previousMonth)
    }

    /// Bu ayın canlı raporu (henüz kapanmadı).
    var liveReport: MonthlyReport? {
        guard let profile, let cycle, let month else { return nil }
        return ReportBuilder.build(cycle: cycle, profile: profile, month: month, categories: categories, previousMonth: nil, debtAtStart: month.debtAtStart, calendar: calendar)
    }

    /// Geçmiş döngülerin raporları, yeniden eskiye. Raporu olmayan eski ay için anında üretilir.
    func pastReports() async -> [MonthlyReport] {
        guard let profile, let cycle else { return [] }
        let salary = SalaryCycle(salaryDay: profile.salaryDay, calendar: calendar)
        let ids = ((try? await repository.availableCycleIDs()) ?? []).filter { $0 != cycle.id }
        var reports: [MonthlyReport] = []
        for id in ids {
            guard let data = try? await repository.loadMonth(cycleID: id) else { continue }
            if let report = data.report {
                reports.append(report)
            } else if let anchor = data.expenses.first?.date ?? Self.anchorDate(for: id, calendar: calendar) {
                let pastCycle = salary.cycle(containing: anchor)
                reports.append(ReportBuilder.build(cycle: pastCycle, profile: profile, month: data, categories: categories, previousMonth: nil, debtAtStart: data.debtAtStart, calendar: calendar))
            }
        }
        return reports
    }

    private static func anchorDate(for cycleID: String, calendar: Calendar) -> Date? {
        let parts = cycleID.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 15))
    }

    func refreshCycleIfNeeded() async {
        guard let profile else { return }
        try? await openCurrentCycle(for: profile)
    }

    // MARK: - Profil

    func completeOnboarding(with profile: Profile) async {
        do {
            try await repository.save(profile: profile)
            try await repository.save(categories: categories)
            self.profile = profile
            try await openCurrentCycle(for: profile)
            phase = .ready
            await refreshExchangeRatesIfStale()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Profilde herhangi bir değişiklik: kaydet, döngüyü gerekirse yenile, bildirimleri kur.
    func update(profile: Profile) async {
        do {
            let salaryDayChanged = self.profile?.salaryDay != profile.salaryDay
            try await repository.save(profile: profile)
            self.profile = profile
            if salaryDayChanged { cycle = nil }
            try await openCurrentCycle(for: profile)
            await rescheduleNotifications()
            SharedStorage.reloadWidgets()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // NOT: Aşağıdaki küçük fonksiyonlar "profili al, değiştir, update'e ver" kalıbını tekrar etmemek için.
    // `inout` parametreli closure, değeri yerinde değiştirir; `&profile` ile adres verilir.
    private func mutateProfile(_ change: (inout Profile) -> Void) async {
        guard var profile else { return }
        change(&profile)
        await update(profile: profile)
    }

    func setSalaryDay(_ day: Int) async { await mutateProfile { $0.salaryDay = day } }

    /// Ana para birimi değişir; her kayıt kendi biriminde kalır, kurlar yeni birime göre hemen yeniden çekilir.
    func setBaseCurrency(_ code: String) async {
        await mutateProfile { profile in
            profile = profile.changingBaseCurrency(to: code)
        }
        await refreshExchangeRates()
    }

    /// Elle kur: otomatik güncelleme kapalıyken kalıcı olur, açıkken bir sonraki çekime kadar geçerlidir.
    func setExchangeRate(_ code: String, rate: Decimal?) async {
        await mutateProfile { profile in
            if let rate, rate > 0 { profile.exchangeRates[code] = rate } else { profile.exchangeRates.removeValue(forKey: code) }
        }
    }
    func setNotificationsEnabled(_ enabled: Bool) async { await mutateProfile { $0.notificationsEnabled = enabled } }

    func upsert(income: IncomeSource) async {
        await mutateProfile { profile in
            if let index = profile.incomes.firstIndex(where: { $0.id == income.id }) {
                profile.incomes[index] = income
            } else {
                profile.incomes.append(income)
            }
        }
    }

    func delete(income: IncomeSource) async {
        await mutateProfile { $0.incomes.removeAll { $0.id == income.id } }
    }

    func upsert(fixedExpense: FixedExpense) async {
        await mutateProfile { profile in
            if let index = profile.fixedExpenses.firstIndex(where: { $0.id == fixedExpense.id }) {
                profile.fixedExpenses[index] = fixedExpense
            } else {
                profile.fixedExpenses.append(fixedExpense)
            }
            // İlk gerçek kalem girilince eski "kaba toplam" görevini tamamlar.
            profile.fixedExpensesEstimate = .zero
            profile.fixedExpensesEstimateCurrency = nil
        }
    }

    func delete(fixedExpense: FixedExpense) async {
        await mutateProfile { profile in
            profile.fixedExpenses.removeAll { $0.id == fixedExpense.id }
            if profile.fixedExpenses.isEmpty {
                profile.fixedExpensesEstimate = .zero
                profile.fixedExpensesEstimateCurrency = nil
            }
        }
    }

    func upsert(debt: Debt) async {
        let isNew = profile?.debts.contains { $0.id == debt.id } == false
        await mutateProfile { profile in
            if let index = profile.debts.firstIndex(where: { $0.id == debt.id }) {
                profile.debts[index] = debt
            } else {
                profile.debts.append(debt)
            }
        }
        if isNew, var month {
            month.registerNewDebt(debt, converter: converter)
            await persist(month)
        }
    }

    func delete(debt: Debt) async {
        if var month {
            month.unregisterDebt(debt, converter: converter)
            await persist(month)
        }
        await mutateProfile { $0.removeDebt(id: debt.id) }
    }

    /// Birikim planını kurar, yeniler ya da kaldırır (nil).
    func setSavingsFund(_ fund: SavingsFund?) async {
        await mutateProfile { $0.savingsFund = fund }
    }

    func setPayoffStrategy(_ strategy: PayoffStrategy) async {
        await mutateProfile { $0.payoffStrategy = strategy }
    }

    /// Taksitli alışveriş: harcama yerine faizsiz borç kaydı; her ay taksit olarak düşer.
    func addInstallment(title: String, total: Money, count: Int) async {
        let day = calendar.component(.day, from: .now)
        await upsert(debt: Debt.installment(title: title, total: total, count: count, dueDay: day))
        saveCount += 1
    }

    /// Her şeyi siler ve ilk açılışa döner. Sadece Profil > Sıfırla.
    func eraseEverything() async {
        try? await repository.eraseAll()
        await notifications.cancelAll()
        profile = nil
        month = nil
        cycle = nil
        templates = []
        categories = SpendingCategory.defaults
        phase = .onboarding
        // Widget eski bakiyeyi göstermesin.
        SharedStorage.reloadWidgets()
    }

    // MARK: - Harcamalar

    func add(_ expense: Expense) async {
        guard var month else { return }
        month.expenses.append(expense)
        await persist(month)
        saveCount += 1
        await rescheduleNotifications()
    }

    func delete(_ expense: Expense) async {
        guard var month else { return }
        month.expenses.removeAll { $0.id == expense.id }
        await persist(month)
    }

    /// Var olan harcamayı günceller (kim aldı, bölüşme, tutar).
    func update(_ expense: Expense) async {
        guard var month, let index = month.expenses.firstIndex(where: { $0.id == expense.id }) else { return }
        month.expenses[index] = expense
        await persist(month)
    }

    /// Ortak bakiyeyi kapatır: mevcut bakiye "ödendi" sayılır.
    func settleSharedBalance() async {
        guard var month else { return }
        month.settledBalance = month.settledBalance + settlementBalance
        await persist(month)
        saveCount += 1
    }

    // MARK: - Kategoriler

    func upsert(category: SpendingCategory) async {
        if let index = categories.firstIndex(where: { $0.id == category.id }) {
            categories[index] = category
        } else {
            categories.append(category)
        }
        try? await repository.save(categories: categories)
    }

    /// Kategori silinince harcamaları "Diğer"e taşınır, kayıp olmaz.
    func delete(category: SpendingCategory) async {
        categories.removeAll { $0.id == category.id }
        try? await repository.save(categories: categories)
        let fallback = categories.first { $0.id == .fixed(8) }?.id ?? categories.first?.id
        guard var month, let fallback else { return }
        for index in month.expenses.indices where month.expenses[index].categoryID == category.id {
            month.expenses[index].categoryID = fallback
        }
        await persist(month)
    }

    /// Hazır şablonu tek dokunuşla harcama olarak kaydeder.
    func apply(_ template: QuickTemplate) async {
        await add(Expense(amount: template.amount, categoryID: template.categoryID, note: template.title))
    }

    // MARK: - Plan (zarflar)

    /// Maaş günü ritüeli: ek harcamalar ve zarf payları onaylanır, ay dosyasına yazılır.
    func confirmPlan(_ plan: SpendingPlan) async {
        guard var month else { return }
        var confirmed = plan
        confirmed.isConfirmed = true
        month.plan = confirmed
        await persist(month)
        saveCount += 1
    }

    /// Şablon değişince hem profil hem de bu ayın onaylanmamış planı güncellenir.
    func updateEnvelopeTemplate(_ envelopes: [Envelope]) async {
        await mutateProfile { $0.envelopeTemplate = envelopes }
        if var month, month.plan?.isConfirmed != true {
            month.plan = nil
            await persist(month)
        }
    }

    // MARK: - Ödemeler

    func setPaid(_ payment: PaymentDue, _ isPaid: Bool) async {
        guard var month else { return }
        switch payment.source {
        case .fixed:
            if isPaid { month.paidFixedExpenseIDs.insert(payment.id) } else { month.paidFixedExpenseIDs.remove(payment.id) }
            await persist(month)
        case .debt(let budgetDebt):
            // NOT: Defter (DebtPaymentLedger) ne düşüldüğünü ay dosyasına yazar; geri alma aynı tutarı iade eder.
            // Borç ve ay birlikte değişir, bu yüzden ikisi de aynı adımda kaydedilir.
            guard var profile, let index = profile.debts.firstIndex(where: { $0.id == budgetDebt.id }) else { return }
            if isPaid {
                DebtPaymentLedger.markPaid(&profile.debts[index], payment: budgetDebt.plannedPayment, charges: budgetDebt.recurringCharges, in: &month)
            } else {
                DebtPaymentLedger.markUnpaid(&profile.debts[index], in: &month)
            }
            await persist(month)
            await update(profile: profile)
        }
        saveCount += 1
        await rescheduleNotifications()
    }

    /// Kart ödemesi elle: bakiye düşer, kayıt tutulur.
    func recordPayment(debtID: Debt.ID, amount: Money, on date: Date = .now) async {
        await mutateProfile { profile in
            guard let index = profile.debts.firstIndex(where: { $0.id == debtID }) else { return }
            profile.debts[index].recordPayment(amount, on: date)
        }
        saveCount += 1
    }

    /// Yeni borçta "bu ayın ödemesini zaten yaptım": takvimde ödendi görünür, borç düşülmez.
    func markCurrentPaymentAlreadyPaid(for debtID: Debt.ID) async {
        guard var month else { return }
        DebtPaymentLedger.markAlreadyPaid(debtID, in: &month)
        await persist(month)
        await rescheduleNotifications()
    }

    private func persist(_ month: MonthData) async {
        // NOT: Önce bellekteki durumu güncelliyoruz ki ekran anında tepki versin; disk yazımı
        // arkadan gelir. Hata olursa kullanıcıya söyleriz ama ekranı geri almayız.
        self.month = month
        do {
            try await repository.save(month: month)
            SharedStorage.reloadWidgets()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func requestAddExpense(_ prefill: AddExpensePrefill) {
        pendingAddExpense = prefill
    }

    /// Widget ya da Siri uygulama kapalıyken harcama yazmış olabilir; öne gelince ay dosyası yeniden okunur.
    func reloadFromDisk() async {
        guard phase == .ready, let profile else { return }
        templates = (try? await repository.loadTemplates()) ?? templates
        cycle = nil
        try? await openCurrentCycle(for: profile)
    }

    // MARK: - Şablonlar

    func addTemplate(title: String, amount: Money, categoryID: SpendingCategory.ID) async {
        let template = QuickTemplate(title: title, amount: amount, categoryID: categoryID, sortOrder: templates.count)
        templates.append(template)
        try? await repository.save(templates: templates)
        SharedStorage.reloadWidgets()
    }

    func removeTemplate(_ template: QuickTemplate) async {
        templates.removeAll { $0.id == template.id }
        try? await repository.save(templates: templates)
        SharedStorage.reloadWidgets()
    }

    // MARK: - Yedek

    func exportBackupData() async throws -> Data {
        try BackupService.encode(try await BackupService.export(from: repository))
    }

    func exportCSV() async throws -> String {
        let bundle = try await BackupService.export(from: repository)
        return CSVExporter.expenses(bundle.months, categories: bundle.categories)
    }

    func restore(from bundle: BackupBundle) async {
        do {
            try await BackupService.restore(bundle, into: repository)
            cycle = nil
            month = nil
            phase = .loading
            await load()
            SharedStorage.reloadWidgets()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // MARK: - Bildirimler

    private func rescheduleNotifications() async {
        guard let profile, let cycle else { return }
        guard profile.notificationsEnabled else {
            await notifications.cancelAll()
            return
        }
        let spentToday = summary?.spentToday ?? .zero
        await notifications.schedule(NotificationPlan(
            payments: unpaidPayments,
            cycle: cycle,
            salaryDay: profile.salaryDay,
            skipEveningNudgeToday: !spentToday.isZero
        ))
    }

    func requestNotificationPermission() async -> Bool {
        await notifications.requestPermission()
    }
}
