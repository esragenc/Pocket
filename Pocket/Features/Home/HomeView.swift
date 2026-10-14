import SwiftUI
import PocketCore

/// Ana ekran: halka, bugün kalan, ay özeti, hızlı şablonlar, son harcamalar ve "−" butonu.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase

    @State private var addRequest: AddExpensePrefill?
    @State private var isPlanning = false
    @State private var isShowingReport = false
    @State private var isShowingProjection = false
    @State private var envelopePeriod: EnvelopePeriod = .month

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: Spacing.xl) {
                    header
                    if appState.needsPlanConfirmation { planPrompt }
                    ring
                    if !appState.advice.isEmpty { adviceCards }
                    outlookCard
                    statsRow
                    templatesRow
                    envelopes
                    if !appState.targetStatuses.isEmpty { targets }
                    if appState.hasSharedCategories { settlement }
                    recentExpenses
                }
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.m)
                .padding(.bottom, 110)
            }

            // NOT: Butonun arkasına zeminden saydama giden bir gradyan; içerik butonun altına girince
            // yumuşakça kaybolur, sert bir kesik görünmez.
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
                .allowsHitTesting(false)

            FloatingActionButton {
                addRequest = AddExpensePrefill()
            }
            .padding(.bottom, Spacing.l)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $addRequest) { request in
            AddExpenseView(prefill: request)
        }
        .sheet(isPresented: $isPlanning) {
            PlanView()
        }
        .sheet(isPresented: $isShowingProjection) {
            NavigationStack {
                ProjectionView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { isShowingProjection = false } } }
            }
        }
        .sheet(isPresented: $isShowingReport) {
            if let live = appState.liveReport {
                NavigationStack {
                    ReportView(report: live, currencyCode: appState.currencyCode, isLive: true)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { isShowingReport = false } } }
                }
            }
        }
        // NOT: `sensoryFeedback` haptic'i deklaratif tetikler: `saveCount` değişince titreşim.
        .sensoryFeedback(.success, trigger: appState.saveCount)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await appState.refreshCycleIfNeeded() }
            }
        }
        // NOT: Deep link ya da Control Center isteği gelince sheet'i açıp isteği tüketiyoruz.
        .onChange(of: appState.pendingAddExpense?.id) { _, _ in
            guard let request = appState.pendingAddExpense else { return }
            addRequest = request
            appState.pendingAddExpense = nil
        }
    }

    // MARK: - Parçalar

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button { isShowingReport = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pocket").font(Typography.title).foregroundStyle(Theme.textPrimary)
                    if let cycle = appState.cycle {
                        HStack(spacing: Spacing.xs) {
                            Text(cycleLabel(cycle))
                            Image(systemName: "chart.pie").font(.caption2)
                        }
                        .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            if let next = appState.unpaidPayments.first {
                let colors = Theme.colors(for: .caramel)
                CategoryChip(title: "\(next.title) · \(next.dueDate.formatted(.dateTime.day().month(.abbreviated)))", symbol: "calendar", colors: colors)
            }
        }
    }

    private var ring: some View {
        ProgressRing(segments: ringSegments) {
            VStack(spacing: Spacing.xs) {
                let isRed = appState.summary?.available.isNegative ?? false
                Text(isRed ? "Aylık açık" : "Bugün kalan").font(Typography.label).foregroundStyle(isRed ? Theme.danger : Theme.textSecondary).textCase(.uppercase)
                AmountText(
                    amount: isRed ? Money(kurus: -(appState.summary?.available.kurus ?? 0)) : (appState.summary?.todayAllowance ?? .zero).roundedToLira,
                    currencyCode: appState.currencyCode,
                    color: isRed || (appState.summary?.todayAllowance.isNegative ?? false) ? Theme.danger : Theme.accentDeep
                )
                if let summary = appState.summary {
                    Text("\(summary.daysRemaining) gün kaldı").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    // NOT: Taban devredeyse açığı saklamıyoruz; kişi zaten harcayacak, ne kadar borçlandığını bilsin.
                    if !summary.borrowing.isZero {
                        Text("bu ay \(summary.borrowing.roundedToLira.formatted(currencyCode: appState.currencyCode)) açık")
                            .font(Typography.caption).foregroundStyle(Theme.warning)
                    }
                }
            }
            .padding(.horizontal, Spacing.xl)
        }
        .frame(width: 250, height: 250)
        .padding(.vertical, Spacing.s)
    }

    private var statsRow: some View {
        HStack(spacing: Spacing.s) {
            StatTile(title: "Harcanan", value: (appState.summary?.spent ?? .zero).formatted(currencyCode: appState.currencyCode))
            StatTile(title: "Kalan", value: (appState.summary?.remaining ?? .zero).formatted(currencyCode: appState.currencyCode), tint: Theme.accentDeep)
            StatTile(title: "Günlük", value: dailyBase.formatted(currencyCode: appState.currencyCode))
        }
    }

    private var templatesRow: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Hızlı ekle").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    ForEach(appState.templates) { template in
                        let colors = Theme.colors(for: appState.category(for: template.categoryID)?.colorToken ?? .sage)
                        Button {
                            Task { await appState.apply(template) }
                        } label: {
                            CategoryChip(
                                title: "\(template.title) \(template.amount.formattedPlain())",
                                symbol: appState.category(for: template.categoryID)?.symbol,
                                colors: colors
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                Task { await appState.removeTemplate(template) }
                            } label: {
                                Label("Şablonu sil", systemImage: "trash")
                            }
                        }
                    }
                    Button {
                        addRequest = AddExpensePrefill(saveAsTemplate: true)
                    } label: {
                        CategoryChip(title: String(localized: "Yeni"), symbol: "plus", colors: Theme.CategoryColors(fill: Theme.surfaceRaised, ink: Theme.textSecondary))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var recentExpenses: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Son harcamalar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            if appState.recentExpenses.isEmpty {
                Card {
                    Text("Henüz harcama yok. Alttaki butona bas, 3 saniye sürer.")
                        .font(Typography.callout).foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(appState.recentExpenses.prefix(12)) { expense in
                        ExpenseRow(expense: expense, category: appState.category(for: expense.categoryID), categories: appState.categories, currencyCode: appState.currencyCode)
                            .swipeToDelete {
                                Task { await appState.delete(expense) }
                            }
                            .contextMenu {
                                if appState.category(for: expense.categoryID)?.sharing != nil {
                                    Button {
                                        var updated = expense
                                        updated.paidBy = expense.paidBy == .me ? .other : .me
                                        Task { await appState.update(updated) }
                                    } label: {
                                        Label(expense.paidBy == .me ? "O aldı olarak işaretle" : "Ben aldım olarak işaretle", systemImage: "arrow.left.arrow.right")
                                    }
                                    Button {
                                        var updated = expense
                                        updated.isShared = expense.isShared == false ? nil : false
                                        Task { await appState.update(updated) }
                                    } label: {
                                        Label(expense.isShared == false ? "Bölüşmeyi aç" : "Bölüşme yok", systemImage: "person.slash")
                                    }
                                }
                                Button(role: .destructive) {
                                    Task { await appState.delete(expense) }
                                } label: {
                                    Label("Sil", systemImage: "trash")
                                }
                            }
                        if expense.id != appState.recentExpenses.prefix(12).last?.id {
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .animation(.snappy, value: appState.expenses.count)
            }
        }
    }

    private var planPrompt: some View {
        Button { isPlanning = true } label: {
            HStack(spacing: Spacing.m) {
                Image(systemName: "sparkles").font(.title3).foregroundStyle(Theme.accentDeep)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bu ayın planı hazır değil").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Text("Ek harcamaları gir, zarfları onayla. Bir dakika sürer.").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
            }
            .padding(Spacing.l)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// İleriye bakış kartı: birikim varsa kalan + ay, herkes için 12 aylık nakit sonucu. Dokununca projeksiyon açılır.
    private var outlookCard: some View {
        let runway = appState.runway
        let fund = appState.profile?.savingsFund
        let projection = appState.projection(startingCash: appState.startingCash, monthlySpending: appState.defaultProjectionSpending, months: 12)
        let isTrouble = runway?.isExhausted == true || projection?.firstNegative != nil
        return Button { isShowingProjection = true } label: {
            Card {
                HStack(spacing: Spacing.m) {
                    Image(systemName: fund == nil ? "chart.line.uptrend.xyaxis" : "leaf.fill").font(.title3).foregroundStyle(isTrouble ? Theme.warning : Theme.accent)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(outlookTitle(runway: runway, fund: fund)).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        Text(outlookSubtitle(runway: runway, fund: fund, projection: projection)).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func outlookTitle(runway: RunwayStatus?, fund: SavingsFund?) -> String {
        guard let runway, let fund else { return String(localized: "12 aylık görünüm") }
        if runway.isExhausted { return String(localized: "Birikim planı bitti") }
        return String(localized: "Birikimden \(runway.remaining.formatted(currencyCode: fund.currencyCode ?? appState.currencyCode)) kaldı")
    }

    private func outlookSubtitle(runway: RunwayStatus?, fund: SavingsFund?, projection: CashProjection?) -> String {
        var parts: [String] = []
        if let runway, let fund, !runway.isExhausted {
            parts.append(String(localized: "\(runway.monthsLeft) ay · ayda \(runway.monthlyDraw.formatted(currencyCode: fund.currencyCode ?? appState.currencyCode))"))
        }
        if let projection, let last = projection.months.last {
            if let negative = projection.firstNegative {
                parts.append(String(localized: "ilk açık \(negative.start.formatted(.dateTime.month(.wide)))"))
            } else {
                parts.append(String(localized: "\(last.start.formatted(.dateTime.month(.abbreviated).year())) sonunda \(projection.closingCash.roundedToLira.formatted(currencyCode: appState.currencyCode))"))
            }
        }
        return parts.joined(separator: " · ")
    }

    private var adviceCards: some View {
        VStack(spacing: Spacing.s) {
            ForEach(appState.advice) { item in
                HStack(alignment: .top, spacing: Spacing.m) {
                    Image(systemName: item.level == .critical ? "exclamationmark.octagon.fill" : (item.level == .warning ? "exclamationmark.triangle.fill" : "lightbulb.fill"))
                        .foregroundStyle(item.level == .critical ? Theme.danger : (item.level == .warning ? Theme.warning : Theme.accentDeep))
                    Text(adviceText(item)).font(Typography.callout).foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.m)
                .background(item.level == .critical ? Theme.dangerSoft : (item.level == .warning ? Theme.warningSoft : Theme.accentSoft), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    private var envelopes: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Zarflar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                Spacer()
                Picker("Dönem", selection: $envelopePeriod) {
                    ForEach(EnvelopePeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 180)
            }
            VStack(spacing: Spacing.s) {
                ForEach(appState.envelopeStatuses) { status in
                    EnvelopeRow(status: status, period: envelopePeriod, currencyCode: appState.currencyCode)
                }
            }
        }
    }

    private var targets: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Hedefler").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    ForEach(appState.targetStatuses) { status in
                        TargetCard(status: status, currencyCode: appState.currencyCode)
                    }
                }
            }
        }
    }

    private var settlement: some View {
        let balance = appState.settlementBalance
        return Card {
            HStack(spacing: Spacing.m) {
                Image(systemName: "person.2.fill").font(.title3).foregroundStyle(Theme.colors(for: .courtBlue).ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ortak bakiye").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                    if balance.isZero {
                        Text("Hesap eşit").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    } else if balance.isNegative {
                        Text("Sen ona \(Money(kurus: -balance.kurus).formatted(currencyCode: appState.currencyCode)) borçlusun").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    } else {
                        Text("O sana \(balance.formatted(currencyCode: appState.currencyCode)) borçlu").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    }
                }
                Spacer()
                if !balance.isZero {
                    Button { Task { await appState.settleSharedBalance() } } label: {
                        Text("Ödendi").font(Typography.caption.weight(.bold))
                            .padding(.horizontal, Spacing.m).padding(.vertical, Spacing.s)
                            .background(Theme.accentSoft, in: Capsule()).foregroundStyle(Theme.accentDeep)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Yardımcılar

    private var ringSegments: [RingSegment] {
        guard let summary = appState.summary, summary.spent.kurus > 0 else { return [] }
        let total = Double(summary.spent.kurus)
        return appState.spendByCategory.map { spend in
            let share = Double(spend.total.kurus) / total
            let token = appState.category(for: spend.categoryID)?.colorToken ?? .sage
            return RingSegment(id: spend.categoryID.uuidString, fraction: share * summary.spentFraction, color: Theme.colors(for: token).ink)
        }
    }

    /// Hiç harcama yapılmasaydı günlük pay ne olurdu; "Günlük" kutusu için.
    private var dailyBase: Money {
        guard let summary = appState.summary, let cycle = appState.cycle else { return .zero }
        let days = max(cycle.dayCount(), 1)
        return Money(kurus: summary.available.kurus / days).roundedToLira
    }

    private func cycleLabel(_ cycle: Cycle) -> String {
        let month = cycle.start.formatted(.dateTime.month(.wide))
        let day = cycle.dayIndex(of: .now)
        return String(localized: "\(month) · \(day). gün")
    }

    /// Çekirdek öneri türünü yerelleştirilmiş cümleye çevirir.
    private func adviceText(_ item: BudgetAdvice) -> String {
        let currency = appState.currencyCode
        switch item.kind {
        case .shortfall(let gap):
            return String(localized: "Gelir, sabit giderleri ve borç ödemelerini karşılamıyor. Açık: \(gap.formatted(currencyCode: currency)). Kartlara sadece asgari öde, abonelikleri gözden geçir.")
        case .subscriptions(let yearly):
            return String(localized: "Abonelikler yılda \(yearly.formatted(currencyCode: currency)). İptal edilebilecek var mı?")
        case .payDebtBeforeSaving(let institution, let rate):
            let rateText = rate.formatted(.number)
            return String(localized: "\(institution) borcunun faizi aylık %\(rateText). Birikimi %5 tampona indirip farkı bu borca vermek daha kârlı.")
        case .minimumOnlyCard(let institution):
            return String(localized: "\(institution) kartına sadece asgari ödüyorsun; borç ay ay büyür. Mümkünse sabit bir tutar belirle.")
        }
    }
}

/// Zarf satırında gösterilecek dönem.
enum EnvelopePeriod: CaseIterable {
    case month, week, day

    var title: LocalizedStringKey {
        switch self {
        case .month: "Ay"
        case .week: "Hafta"
        case .day: "Gün"
        }
    }
}

/// Zarf satırı: ikon, ad, dolgu çubuğu, seçili döneme göre kalan.
struct EnvelopeRow: View {
    var status: EnvelopeStatus
    var period: EnvelopePeriod
    var currencyCode: String

    private var colors: Theme.CategoryColors { Theme.colors(for: status.envelope.colorToken) }

    private var amount: Money {
        if status.envelope.isSavings { return status.planned }
        switch period {
        case .month: return status.remaining
        case .week: return status.weeklyAllowance
        case .day: return status.todayAllowance
        }
    }

    private var caption: LocalizedStringKey {
        if status.envelope.isSavings { return "kenara ayrıldı" }
        switch period {
        case .month: return "bu ay kalan"
        case .week: return "bu hafta"
        case .day: return "bugün"
        }
    }

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: status.envelope.symbol)
                .font(.callout.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(colors.fill, in: Circle())
                .foregroundStyle(colors.ink)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(status.envelope.name).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(amount.formatted(currencyCode: currencyCode))
                        .font(Typography.headline).monospacedDigit()
                        .foregroundStyle(amount.isNegative || status.isOver ? Theme.danger : Theme.textPrimary)
                        .contentTransition(.numericText())
                }
                HStack {
                    Text(caption).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(status.spent.formatted(currencyCode: currencyCode)) / \(status.planned.formatted(currencyCode: currencyCode))")
                        .font(Typography.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
                }
                if !status.envelope.isSavings {
                    // NOT: GeometryReader ebeveyn genişliğini verir; çubuk dolgusunu oranla çizmek için.
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line)
                            Capsule()
                                .fill(status.isOver ? Theme.danger : (status.fraction > 0.85 ? Theme.warning : colors.ink))
                                .frame(width: geometry.size.width * status.fraction)
                                .animation(.spring(duration: 0.5), value: status.fraction)
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(Spacing.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .animation(.snappy, value: period)
    }
}

/// Hedef kartı: kategori, kalan, dolgu çubuğu.
struct TargetCard: View {
    var status: TargetStatus
    var currencyCode: String

    var body: some View {
        let colors = Theme.colors(for: status.category.colorToken)
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: status.category.symbol).font(.caption.weight(.semibold)).foregroundStyle(colors.ink)
                Text(status.category.name).font(Typography.caption).foregroundStyle(Theme.textPrimary)
            }
            Text(status.remaining.formatted(currencyCode: currencyCode))
                .font(Typography.headline).monospacedDigit()
                .foregroundStyle(status.isOver ? Theme.danger : Theme.textPrimary)
            Text(status.isOver ? "hedef aşıldı" : "kaldı · hedef \(status.target.amount.formatted(currencyCode: currencyCode))")
                .font(Typography.label).foregroundStyle(Theme.textSecondary)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(status.isOver ? Theme.danger : colors.ink).frame(width: geometry.size.width * status.fraction)
                }
            }
            .frame(height: 5)
        }
        .padding(Spacing.m)
        .frame(width: 170, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

/// Liste satırı: ikon, kategori, not, tutar.
struct ExpenseRow: View {
    var expense: Expense
    var category: SpendingCategory?
    var categories: [SpendingCategory] = []
    var currencyCode: String

    private var isShared: Bool { expense.sharingRule(in: categories) != nil }

    var body: some View {
        let colors = Theme.colors(for: category?.colorToken ?? .sage)
        HStack(spacing: Spacing.m) {
            Image(systemName: category?.symbol ?? "questionmark")
                .font(.callout.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(colors.fill, in: Circle())
                .foregroundStyle(colors.ink)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Spacing.xs) {
                    Text(category?.name ?? "Diğer").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    if isShared {
                        Text(expense.paidBy == .me ? "½ ben" : "½ o")
                            .font(Typography.label)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.colors(for: .courtBlue).fill, in: Capsule())
                            .foregroundStyle(Theme.colors(for: .courtBlue).ink)
                    }
                }
                Text(expense.note?.isEmpty == false ? expense.note! : expense.date.formatted(.dateTime.hour().minute()))
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("−" + expense.budgetAmount(in: categories).formatted(currencyCode: currencyCode))
                    .font(Typography.headline).monospacedDigit().foregroundStyle(Theme.textPrimary)
                if let original = expense.originalAmount, let code = expense.originalCurrency {
                    Text(original.formatted(currencyCode: code)).font(Typography.label).foregroundStyle(Theme.textSecondary)
                } else if isShared {
                    Text("fiş \(expense.amount.formatted(currencyCode: currencyCode))")
                        .font(Typography.label).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
    }
}

#Preview("Dolu") {
    HomeView().environment(PreviewData.populatedState())
}

#Preview("Boş") {
    HomeView().environment(PreviewData.freshState())
}
