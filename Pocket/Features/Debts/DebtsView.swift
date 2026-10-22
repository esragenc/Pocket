import SwiftUI
import PocketCore

/// Borçlar sekmesi: toplam borç, borçsuz tarih, strateji, borç kartları ve ek ödeme simülasyonu.
struct DebtsView: View {
    @Environment(AppState.self) private var appState
    @State private var editing: Debt?
    @State private var paying: Debt?
    @State private var isAdding = false
    @State private var extraPayment: Double = 0

    private var debts: [Debt] { appState.listedDebts }
    private var currency: String { appState.currencyCode }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    if debts.isEmpty {
                        emptyState
                    } else {
                        hero
                        strategyPicker
                        extraPaymentCard
                        debtList
                    }
                }
                .padding(Spacing.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Borçlar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $isAdding) { EditDebtView(debt: nil) }
            .sheet(item: $editing) { EditDebtView(debt: $0) }
            .sheet(item: $paying) { RecordPaymentView(debt: $0) }
        }
    }

    private var emptyState: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Borç yok").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text("Kredi kartı, kredi, taksit ya da kişiye borç ekle. Borçsuz olacağın tarihi ve ek ödemenin kazandırdığını göstereyim.")
                    .font(Typography.callout).foregroundStyle(Theme.textSecondary)
                Button { isAdding = true } label: { Text("Borç ekle") }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var hero: some View {
        let total = appState.profile?.totalDebtInBase ?? .zero
        let payments = appState.profile?.debtPaymentsTotal ?? .zero
        return Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Toplam borç").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                        AmountText(amount: total, currencyCode: currency, font: Typography.hero, color: Theme.textPrimary)
                    }
                    Spacer()
                }
                HStack(spacing: Spacing.s) {
                    StatTile(title: "Aylık ödeme", value: payments.formatted(currencyCode: currency))
                    StatTile(title: "Borçsuz", value: appState.debtFreeDate.map { $0.formatted(.dateTime.month(.abbreviated).year()) } ?? "∞", tint: appState.debtFreeDate == nil ? Theme.danger : Theme.accentDeep)
                }
                if appState.debtFreeDate == nil {
                    Text("En az bir borçta ödeme faizi karşılamıyor; borç hiç bitmez. Ödemeyi artır.")
                        .font(Typography.caption).foregroundStyle(Theme.danger)
                }
            }
        }
    }

    private var strategyPicker: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Picker("Strateji", selection: Binding(
                get: { appState.profile?.payoffStrategy ?? .avalanche },
                set: { strategy in Task { await appState.setPayoffStrategy(strategy) } }
            )) {
                Text("Çığ · önce pahalı").tag(PayoffStrategy.avalanche)
                Text("Kartopu · önce küçük").tag(PayoffStrategy.snowball)
            }
            .pickerStyle(.segmented)
            Text(appState.profile?.payoffStrategy == .snowball
                 ? "En küçük borç önce biter; hızlı zafer motivasyon verir."
                 : "En yüksek faizli borç önce; toplam faiz en az olur.")
                .font(Typography.caption).foregroundStyle(Theme.textSecondary)
        }
    }

    private var extraPaymentCard: some View {
        let first = debts.first
        let extra = Money(lira: Int(extraPayment))
        let extraCurrency = first?.currencyCode ?? currency
        let savings = first.flatMap { DebtSimulator.savings(for: $0, extraMonthly: extra) }
        return Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Ayda fazladan").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                HStack(alignment: .firstTextBaseline) {
                    AmountText(amount: extra, currencyCode: extraCurrency, font: Typography.title, color: Theme.accentDeep)
                    Spacer()
                    if let first { Text("→ \(first.institution)").font(Typography.caption).foregroundStyle(Theme.textSecondary) }
                }
                // NOT: Slider Double ister; Money'ye çevirip simülasyonu her kaydırmada yeniden çalıştırıyoruz.
                // Hesap saf ve hızlı olduğu için canlı güncelleme sorun değil.
                Slider(value: $extraPayment, in: 0...(extraCurrency == "TRY" ? 10_000 : 500), step: extraCurrency == "TRY" ? 250 : 10).tint(Theme.accent)
                if extra.isZero {
                    Text("Kaydır: ilk sıradaki borca ek ödeme ne kazandırır?").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                } else if let savings {
                    Text("\(savings.monthsSaved) ay erken biter, \(savings.interestSaved.formatted(currencyCode: extraCurrency)) daha az faiz.")
                        .font(Typography.callout).foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                }
            }
        }
    }

    private var debtList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Sıra").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            ForEach(Array(debts.enumerated()), id: \.element.id) { index, debt in
                DebtCard(
                    debt: debt,
                    rank: index + 1,
                    currencyCode: debt.currencyCode ?? currency,
                    baseEquivalent: debt.currencyCode == nil ? nil : appState.converter.toBase(debt.remaining, from: debt.currencyCode),
                    linkedExpenses: appState.profile?.fixedExpenses(chargedTo: debt.id) ?? [],
                    cardExpensesThisCycle: debt.kind == .creditCard ? appState.cardExpensesThisCycle(for: debt.id) : .zero,
                    onRecordPayment: debt.kind == .creditCard ? { paying = debt } : nil
                )
                .onTapGesture { editing = debt }
            }
        }
    }
}

/// Tek borç kartı: kurum, tür, kalan, aylık ödeme, vade, kapanış tarihi ve ilerleme.
struct DebtCard: View {
    var debt: Debt
    var rank: Int
    var currencyCode: String
    var baseEquivalent: Money? = nil
    var linkedExpenses: [FixedExpense] = []
    var cardExpensesThisCycle: Money = .zero
    /// Kartlarda: "Ödeme kaydet" düğmesi. nil ise düğme yok (taksitli borçlar takvimden ödenir).
    var onRecordPayment: (() -> Void)? = nil

    private var projection: DebtProjection { DebtSimulator.project(debt) }
    @Environment(AppState.self) private var appState
    private var appStateBase: String { appState.currencyCode }

    private var kindTitle: LocalizedStringKey {
        switch debt.kind {
        case .creditCard: "Kredi kartı"
        case .loan: "Kredi"
        case .installment: "Taksit"
        case .personal: "Kişiye borç"
        }
    }

    private var colors: Theme.CategoryColors {
        switch debt.kind {
        case .creditCard: Theme.colors(for: .oxblood)
        case .loan: Theme.colors(for: .classicBlue)
        case .installment: Theme.colors(for: .caramel)
        case .personal: Theme.colors(for: .pinkLavender)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Text("\(rank)").font(Typography.caption.weight(.bold)).frame(width: 24, height: 24)
                    .background(colors.fill, in: Circle()).foregroundStyle(colors.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(debt.institution).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    HStack(spacing: Spacing.xs) {
                        Text(kindTitle)
                        if debt.monthlyRatePercent > 0 { Text("· %\(debt.monthlyRatePercent.formatted()) / ay") }
                        if let count = debt.remainingInstallments { Text("· \(count) taksit") }
                    }
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(amount: debt.remaining, currencyCode: currencyCode, font: Typography.title)
                    if let baseEquivalent, baseEquivalent != debt.remaining {
                        Text("≈ \(baseEquivalent.formatted(currencyCode: appStateBase))").font(Typography.label).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            HStack(spacing: Spacing.s) {
                StatTile(title: debt.kind == .creditCard ? "Plan" : "Aylık", value: debt.plannedPayment.isZero ? "—" : debt.plannedPayment.formatted(currencyCode: currencyCode))
                StatTile(title: "Vade", value: "\(debt.dueDay)")
                StatTile(
                    title: "Bitiş",
                    value: projection.neverEnds ? "∞" : (projection.payoffDate?.formatted(.dateTime.month(.abbreviated).year(.twoDigits)) ?? "—"),
                    tint: projection.neverEnds ? Theme.danger : Theme.accentDeep
                )
            }
            if !projection.neverEnds, projection.totalInterest.kurus > 0 {
                Text("Toplam faiz \(projection.totalInterest.formatted(currencyCode: currencyCode)) · \(projection.months) ay")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            if !linkedExpenses.isEmpty {
                Text("Karttan çekilen: \(linkedExpenses.map(\.name).joined(separator: ", ")) · ayda \(debt.recurringCharges.formatted(currencyCode: currencyCode)) · dönem borcu \(debt.statementBalance.formatted(currencyCode: currencyCode))")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            if !cardExpensesThisCycle.isZero {
                Text("Bu ay kartla harcanan \(cardExpensesThisCycle.formatted(currencyCode: appStateBase)); bütçeden düştü, ekstrede göreceksin.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            if let onRecordPayment {
                HStack {
                    if let last = debt.lastPayment {
                        Text("Son ödeme \(last.date.formatted(.dateTime.day().month(.abbreviated))) · \(last.amount.formatted(currencyCode: currencyCode))")
                            .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    } else if debt.plannedPayment.isZero, !debt.remaining.isZero {
                        Text("Aylık plan gir, bütçeden düşsün.").font(Typography.caption).foregroundStyle(Theme.warning)
                    }
                    Spacer()
                    Button(action: onRecordPayment) {
                        Label("Ödeme kaydet", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(.bordered).tint(Theme.accent).font(Typography.caption.weight(.semibold))
                }
            }
        }
        .padding(Spacing.l)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }
}

#Preview {
    DebtsView().environment(PreviewData.populatedState())
}
