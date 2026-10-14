import SwiftUI
import PocketCore

/// İleriye bakış: ay ay nakit projeksiyonu. Üstte sonuç cümlesi, ortada tablo, altta hedef ve ayarlar.
/// Harcama ve başlangıç nakdi burada geçici taslaktır (kaydedilmez); artı hesap ve asgari harcama profile yazılır.
struct ProjectionView: View {
    @Environment(AppState.self) private var appState

    @State private var months = 12
    @State private var spendingText = ""
    @State private var cashText = ""
    @State private var overdraftText = ""
    @State private var minimumText = ""
    @State private var isLoaded = false

    private var currency: String { appState.currencyCode }
    private var spending: Money { MoneyParser.parse(spendingText) ?? .zero }
    private var cash: Money { MoneyParser.parse(cashText) ?? .zero }
    private var projection: CashProjection? { appState.projection(startingCash: cash, monthlySpending: spending, months: months) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                horizonPicker
                if let projection {
                    resultCard(projection)
                    inputsCard
                    goalCard(projection)
                    tableCard(projection)
                }
                settingsCard
                Text("Bugünkü kurla ve her ay aynı harcama varsayımıyla tahmin. Gerçek rakamlar ay sonu raporunda.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding(Spacing.l)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("İleriye bakış")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: load)
        .onDisappear(perform: saveSettings)
    }

    // MARK: - Parçalar

    private var horizonPicker: some View {
        Picker("Ufuk", selection: $months.animation(.snappy)) {
            Text("6 ay").tag(6)
            Text("12 ay").tag(12)
            Text("24 ay").tag(24)
        }
        .pickerStyle(.segmented)
    }

    private func resultCard(_ projection: CashProjection) -> some View {
        let closing = projection.closingCash
        return Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(horizonLabel(projection)).font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                AmountText(amount: closing.roundedToLira, currencyCode: currency, font: Typography.hero, color: color(for: closing, limit: projection.overdraftLimit))
                Text(outlookSentence(projection)).font(Typography.callout).foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inputsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Varsayımlar").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                LabeledContent("Şu anki nakit") {
                    MoneyField(text: $cashText, placeholder: "0", symbol: Currency.symbol(for: currency)).frame(maxWidth: 180)
                }
                LabeledContent("Aylık harcama") {
                    MoneyField(text: $spendingText, placeholder: "0", symbol: Currency.symbol(for: currency)).frame(maxWidth: 180)
                }
                Text("Sabit giderler ve borç ödemeleri dışındaki her şey: market, ulaşım, keyif.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func goalCard(_ projection: CashProjection) -> some View {
        let zeroFloor = appState.maximumSpending(startingCash: cash, floor: .zero, months: months) ?? .zero
        let overdraftFloor = appState.maximumSpending(startingCash: cash, floor: Money(kurus: -projection.overdraftLimit.kurus), months: months) ?? .zero
        return Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Hedef").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                goalRow(title: "Nakit hiç eksiye düşmesin", maximum: zeroFloor)
                if !projection.overdraftLimit.isZero {
                    goalRow(title: "Artı hesap sınırında kal", maximum: overdraftFloor)
                }
                if zeroFloor.isZero {
                    Text("Sıfır harcamayla bile açık var. Bu dönemde asgari harcamanla yaşa, açığı birikim ya da artı hesap karşılasın; tablo ne zaman toparlayacağını gösterir.")
                        .font(Typography.caption).foregroundStyle(Theme.danger)
                }
            }
        }
    }

    private func goalRow(title: LocalizedStringKey, maximum: Money) -> some View {
        HStack {
            Text(title).font(Typography.callout).foregroundStyle(Theme.textSecondary)
            Spacer()
            Button {
                withAnimation(.snappy) { spendingText = maximum.formattedPlain() }
            } label: {
                Text("ayda en fazla \(maximum.formatted(currencyCode: currency))")
                    .font(Typography.caption.weight(.semibold))
            }
            .buttonStyle(.bordered).tint(Theme.accent)
            .disabled(maximum.isZero)
        }
    }

    private func tableCard(_ projection: CashProjection) -> some View {
        Card {
            VStack(spacing: Spacing.s) {
                HStack {
                    Text("Ay").frame(width: 56, alignment: .leading)
                    Text("Gelir").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("Zorunlu").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("Ay sonu").frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                ForEach(projection.months) { month in
                    ProjectionRow(month: month, limit: projection.overdraftLimit, currencyCode: currency)
                }
            }
        }
    }

    private var settingsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Güvenlik ağı").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                LabeledContent("Artı hesap limiti") {
                    MoneyField(text: $overdraftText, placeholder: "0", symbol: Currency.symbol(for: currency)).frame(maxWidth: 180)
                }
                LabeledContent("Asgari aylık harcama") {
                    MoneyField(text: $minimumText, placeholder: "0", symbol: Currency.symbol(for: currency)).frame(maxWidth: 180)
                }
                Text("Asgari harcama: zor aylarda bile yapacağın market ve ulaşım gibi harcamalar. Harcanabilir bunun altına düşerse ana ekran bu tabanı kullanır ve açığı açıkça gösterir.")
                    .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - Yardımcılar

    private func horizonLabel(_ projection: CashProjection) -> String {
        guard let last = projection.months.last else { return "" }
        return String(localized: "\(last.start.formatted(.dateTime.month(.wide).year())) sonunda")
    }

    private func outlookSentence(_ projection: CashProjection) -> String {
        guard let negative = projection.firstNegative else {
            return String(localized: "Nakit hiç eksiye düşmüyor.")
        }
        let first = negative.start.formatted(.dateTime.month(.wide))
        let lowest = projection.lowestCash.roundedToLira.formatted(currencyCode: currency)
        if let beyond = projection.firstBeyondOverdraft, !projection.overdraftLimit.isZero {
            return String(localized: "İlk açık \(first); \(beyond.start.formatted(.dateTime.month(.wide)))'da artı hesap da yetmiyor. En dip \(lowest).")
        }
        if let recovery = projection.recovery {
            return String(localized: "İlk açık \(first), en dip \(lowest). \(recovery.start.formatted(.dateTime.month(.wide)))'da tekrar artıya çıkıyorsun.")
        }
        return String(localized: "İlk açık \(first), en dip \(lowest). Bu ufukta toparlanma yok.")
    }

    private func color(for amount: Money, limit: Money) -> Color {
        if amount < Money(kurus: -limit.kurus) { return Theme.danger }
        if amount.isNegative { return Theme.warning }
        return Theme.accentDeep
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        cashText = appState.startingCash.formattedPlain()
        spendingText = appState.defaultProjectionSpending.roundedToLira.formattedPlain()
        overdraftText = appState.profile?.overdraftLimit.isZero == false ? (appState.profile?.overdraftLimit.formattedPlain() ?? "") : ""
        minimumText = appState.profile?.minimumMonthlySpending.isZero == false ? (appState.profile?.minimumMonthlySpending.formattedPlain() ?? "") : ""
    }

    private func saveSettings() {
        let overdraft = MoneyParser.parse(overdraftText) ?? .zero
        let minimum = MoneyParser.parse(minimumText) ?? .zero
        guard let profile = appState.profile else { return }
        Task {
            if profile.overdraftLimit != overdraft { await appState.setOverdraftLimit(overdraft) }
            if profile.minimumMonthlySpending != minimum { await appState.setMinimumMonthlySpending(minimum) }
        }
    }
}

/// Tablonun bir satırı: ay, gelir, zorunlu, ay sonu nakit. Eksi sarı, artı hesabı aşan kırmızı.
private struct ProjectionRow: View {
    var month: ProjectedMonth
    var limit: Money
    var currencyCode: String

    private var tint: Color {
        if month.closingCash < Money(kurus: -limit.kurus) { return Theme.danger }
        if month.closingCash.isNegative { return Theme.warning }
        return Theme.textPrimary
    }

    var body: some View {
        HStack {
            Text(month.start.formatted(.dateTime.month(.abbreviated).year(.twoDigits)))
                .frame(width: 56, alignment: .leading).foregroundStyle(Theme.textSecondary)
            Text(month.income.roundedToLira.formatted(currencyCode: currencyCode)).frame(maxWidth: .infinity, alignment: .trailing)
            Text(month.commitments.roundedToLira.formatted(currencyCode: currencyCode)).frame(maxWidth: .infinity, alignment: .trailing)
            Text(month.closingCash.roundedToLira.formatted(currencyCode: currencyCode))
                .frame(maxWidth: .infinity, alignment: .trailing).foregroundStyle(tint).fontWeight(.semibold)
        }
        .font(Typography.caption).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

#Preview {
    NavigationStack { ProjectionView() }.environment(PreviewData.savingsState())
}
