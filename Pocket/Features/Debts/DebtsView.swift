import SwiftUI
import PocketCore

/// Borçlar sekmesi: aylık borç takibi. Toplam borç, bu ay ödenen, ay başından beri erime; borç başına
/// bakiye, ay başı bakiyesi, son ödeme. Ödeme buradan kaydedilir, bakiye dokunup düzenlenir.
///
/// NOT: Faiz simülasyonu, strateji ve ek ödeme kaydırıcısı kaldırıldı; çekirdekte duruyor ama ekran
/// "borcum azalıyor mu" sorusundan fazlasını sormuyor.
struct DebtsView: View {
    @Environment(AppState.self) private var appState
    @State private var editing: Debt?
    @State private var paying: Debt?
    @State private var isAdding = false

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
                Text("Kredi kartı, kredi, taksit ya da kişiye borç ekle. Her ay bakiyeyi güncelle, ödediğin tutar bütçeden düşsün.")
                    .font(Typography.callout).foregroundStyle(Theme.textSecondary)
                Button { isAdding = true } label: { Text("Borç ekle") }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var hero: some View {
        let profile = appState.activeProfile
        let total = profile?.totalDebtInBase ?? .zero
        let paid = profile?.debtPaidThisCycle ?? .zero
        let startTotal = appState.debtTotalAtCycleStart
        return Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Toplam borç").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                    AmountText(amount: total, currencyCode: currency, font: Typography.hero, color: Theme.textPrimary)
                }
                HStack(spacing: Spacing.s) {
                    StatTile(title: "Bu ay ödenen", value: paid.formatted(currencyCode: currency), tint: Theme.accentDeep)
                    StatTile(title: "Ay başından beri", value: changeLabel(from: startTotal, to: total), tint: total < startTotal ? Theme.accentDeep : (total > startTotal ? Theme.danger : Theme.textPrimary))
                }
            }
        }
    }

    private func changeLabel(from start: Money, to now: Money) -> String {
        let delta = now - start
        if delta.isZero { return String(localized: "değişmedi") }
        let sign = delta.isNegative ? "−" : "+"
        return "\(sign)\(Money(kurus: abs(delta.kurus)).formatted(currencyCode: currency))"
    }

    private var debtList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Borçlar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            ForEach(debts) { debt in
                DebtCard(
                    debt: debt,
                    currencyCode: debt.currencyCode ?? currency,
                    baseEquivalent: debt.currencyCode == nil ? nil : appState.converter.toBase(debt.remaining, from: debt.currencyCode),
                    balanceAtStart: appState.debtBalanceAtCycleStart(for: debt.id),
                    linkedExpenses: appState.profile?.fixedExpenses(chargedTo: debt.id) ?? [],
                    onRecordPayment: { paying = debt }
                )
                .onTapGesture { editing = debt }
            }
            Text("Karta dokunup bakiyeyi ekstreye göre güncelle. Ödediğin tutar bu ayın bütçesinden düşer.")
                .font(Typography.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}

/// Tek borç kartı: kurum, tür, bakiye, ay başı bakiyesi, bu ay ödenen, son ödeme ve "Ödeme kaydet".
struct DebtCard: View {
    var debt: Debt
    var currencyCode: String
    var baseEquivalent: Money? = nil
    var balanceAtStart: Money? = nil
    var linkedExpenses: [FixedExpense] = []
    var onRecordPayment: () -> Void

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
                Image(systemName: debt.kind == .creditCard ? "creditcard.fill" : "banknote.fill")
                    .font(.callout.weight(.semibold)).frame(width: 36, height: 36)
                    .background(colors.fill, in: Circle()).foregroundStyle(colors.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(debt.institution).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    HStack(spacing: Spacing.xs) {
                        Text(kindTitle)
                        if let count = debt.remainingInstallments { Text("· \(count) taksit") }
                        if !debt.plannedPayment.isZero { Text("· plan \(debt.plannedPayment.formatted(currencyCode: currencyCode))") }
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
                StatTile(title: "Ay başı", value: (balanceAtStart ?? debt.remaining).formatted(currencyCode: currencyCode))
                StatTile(title: "Bu ay ödenen", value: debt.paidThisCycle.formatted(currencyCode: currencyCode), tint: debt.paidThisCycle.isZero ? Theme.textPrimary : Theme.accentDeep)
            }
            if !linkedExpenses.isEmpty {
                Text("Karttan çekilen: \(linkedExpenses.map(\.name).joined(separator: ", ")) · ayda \(debt.recurringCharges.formatted(currencyCode: currencyCode))")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            HStack {
                if let last = debt.lastPayment {
                    Text("Son ödeme \(last.date.formatted(.dateTime.day().month(.abbreviated))) · \(last.amount.formatted(currencyCode: currencyCode))")
                        .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(action: onRecordPayment) {
                    Label("Ödeme kaydet", systemImage: "checkmark.circle")
                }
                .buttonStyle(.bordered).tint(Theme.accent).font(Typography.caption.weight(.semibold))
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
