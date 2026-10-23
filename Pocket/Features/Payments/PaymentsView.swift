import SwiftUI
import PocketCore

/// Bu döngünün ödeme takvimi: yaklaşan, gecikmiş ve ödenmiş sabit giderler; abonelik yıllık toplamı.
struct PaymentsView: View {
    @Environment(AppState.self) private var appState
    @State private var editingExpense: FixedExpense?
    @State private var editingDebt: Debt?
    @State private var isAddingExpense = false
    @State private var showsCalendar = false
    @State private var payingCard: Debt?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    summaryCard
                    if appState.payments.isEmpty {
                        emptyState
                    } else {
                        Picker("Görünüm", selection: $showsCalendar.animation(.snappy)) {
                            Text("Liste").tag(false)
                            Text("Takvim").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if showsCalendar, let cycle = appState.cycle {
                            PaymentCalendarView(cycle: cycle, payments: appState.payments, currencyCode: appState.currencyCode)
                        } else {
                            paymentList
                        }
                    }
                    subscriptionsCard
                    cardsSection
                }
                .padding(Spacing.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Ödemeler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAddingExpense = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $isAddingExpense) { EditFixedExpenseView(expense: nil) }
            .sheet(item: $editingExpense) { expense in EditFixedExpenseView(expense: expense) }
            .sheet(item: $editingDebt) { debt in EditDebtView(debt: debt) }
            .sheet(item: $payingCard) { RecordPaymentView(debt: $0) }
        }
    }

    private var summaryCard: some View {
        let converter = appState.converter
        let unpaid = appState.unpaidPayments.map { converter.toBase($0.amount, from: $0.currencyCode) }.sum()
        return Card {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Bu ay ödenecek").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                    AmountText(amount: unpaid, currencyCode: appState.currencyCode, font: Typography.title)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Spacing.xs) {
                    Text("Ödendi").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                    Text("\(appState.payments.filter(\.isPaid).count) / \(appState.payments.count)")
                        .font(Typography.title).monospacedDigit().foregroundStyle(Theme.accentDeep)
                }
            }
        }
    }

    private var emptyState: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Henüz sabit gider yok").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text("Kira, faturalar ve abonelikleri ekle. Vade gününden 2 gün önce ve vade günü hatırlatırım.")
                    .font(Typography.callout).foregroundStyle(Theme.textSecondary)
                Button { isAddingExpense = true } label: { Text("Sabit gider ekle") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var paymentList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Takvim").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            VStack(spacing: 0) {
                ForEach(appState.payments) { payment in
                    PaymentRow(payment: payment, currencyCode: appState.currencyCode, converter: appState.converter, detail: paymentDetail(payment)) { isPaid in
                        Task { await appState.setPaid(payment, isPaid) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        switch payment.source {
                        case .fixed(let expense): editingExpense = expense
                        case .debt(let debt): editingDebt = debt
                        }
                    }
                    if payment.id != appState.payments.last?.id {
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    /// Kart ödemesinin altına "Netflix, Spotify dahil" gibi not.
    private func paymentDetail(_ payment: PaymentDue) -> String? {
        guard case .debt(let debt) = payment.source, let profile = appState.profile else { return nil }
        let names = profile.fixedExpenses(chargedTo: debt.id).map(\.name)
        return names.isEmpty ? nil : String(localized: "\(names.joined(separator: ", ")) dahil")
    }

    /// Kartlar takvimde tik olarak değil, kısayol olarak durur: son ödeme günü ve "Ödeme kaydet".
    @ViewBuilder
    private var cardsSection: some View {
        let cards = appState.listedDebts.filter { $0.kind == .creditCard }
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Kartlar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                VStack(spacing: 0) {
                    ForEach(cards) { card in
                        HStack(spacing: Spacing.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.institution).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                                Text(cardCaption(card)).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Button { payingCard = card } label: { Text("Ödeme kaydet").font(Typography.caption.weight(.semibold)) }
                                .buttonStyle(.bordered).tint(Theme.accent)
                        }
                        .padding(.horizontal, Spacing.l).padding(.vertical, Spacing.m)
                        if card.id != cards.last?.id { Divider().overlay(Theme.line) }
                    }
                }
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                Text("Kart ödemesi takvimde tik değil; ödediğin tutarı kaydedersin, bakiye ve bütçe ona göre düşer.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func cardCaption(_ card: Debt) -> String {
        let code = card.currencyCode ?? appState.currencyCode
        var parts = [String(localized: "son ödeme ayın \(card.dueDay). günü")]
        if !card.paidThisCycle.isZero {
            parts.append(String(localized: "bu ay \(card.paidThisCycle.formatted(currencyCode: code)) ödendi"))
        } else if !card.plannedPayment.isZero {
            parts.append(String(localized: "plan \(card.plannedPayment.formatted(currencyCode: code))"))
        }
        return parts.joined(separator: " · ")
    }

    private var subscriptionsCard: some View {
        Group {
            if let profile = appState.profile, !profile.subscriptions.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text("Abonelikler").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                        HStack(alignment: .firstTextBaseline) {
                            Text("Yılda").font(Typography.callout).foregroundStyle(Theme.textSecondary)
                            AmountText(amount: profile.subscriptionsYearlyTotal, currencyCode: appState.currencyCode, font: Typography.title, color: Theme.warning)
                        }
                        Text(profile.subscriptions.map(\.name).joined(separator: " · "))
                            .font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }
}

/// Tek ödeme satırı: durum rengi, ad, vade, tutar ve "ödendi" tiki.
struct PaymentRow: View {
    var payment: PaymentDue
    var currencyCode: String
    var converter: CurrencyConverter? = nil
    var detail: String? = nil
    var onToggle: (Bool) -> Void

    var body: some View {
        let status = payment.status(on: .now)
        HStack(spacing: Spacing.m) {
            Button { onToggle(!payment.isPaid) } label: {
                Image(systemName: payment.isPaid ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(payment.isPaid ? Theme.accent : Theme.textSecondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Spacing.xs) {
                    Text(payment.title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        .strikethrough(payment.isPaid, color: Theme.textSecondary)
                    if payment.isDebt {
                        Text("borç").font(Typography.label)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.colors(for: .oxblood).fill, in: Capsule())
                            .foregroundStyle(Theme.colors(for: .oxblood).ink)
                    }
                }
                Text(statusText(status)).font(Typography.caption).foregroundStyle(statusColor(status))
                if let detail {
                    Text(detail).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(payment.amount.formatted(currencyCode: payment.currencyCode ?? currencyCode))
                    .font(Typography.headline).monospacedDigit()
                    .foregroundStyle(payment.isPaid ? Theme.textSecondary : Theme.textPrimary)
                if let converter, let code = payment.currencyCode, code != converter.baseCode, converter.rate(for: code) != nil {
                    Text("≈ \(converter.toBase(payment.amount, from: code).formatted(currencyCode: converter.baseCode))")
                        .font(Typography.label).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .sensoryFeedback(.success, trigger: payment.isPaid)
    }

    private func statusText(_ status: PaymentDue.Status) -> String {
        let day = payment.dueDate.formatted(.dateTime.day().month(.abbreviated))
        switch status {
        case .paid: return String(localized: "Ödendi · \(day)")
        case .overdue: return String(localized: "Gecikti · \(day)")
        case .dueSoon(let days): return days == 0 ? String(localized: "Bugün son gün") : String(localized: "\(days) gün kaldı · \(day)")
        case .upcoming: return day
        }
    }

    private func statusColor(_ status: PaymentDue.Status) -> Color {
        switch status {
        case .paid: Theme.accent
        case .overdue: Theme.danger
        case .dueSoon: Theme.warning
        case .upcoming: Theme.textSecondary
        }
    }
}

#Preview {
    PaymentsView().environment(PreviewData.populatedState())
}
