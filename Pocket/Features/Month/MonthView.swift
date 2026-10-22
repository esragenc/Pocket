import SwiftUI
import PocketCore

/// "Bu ay" sekmesi: zarf halkaları, bu ayın planı, hedefler, ortak bakiye, ileriye bakış ve geçmiş aylar.
/// Ana ekran sadece harcama girişi ve "ne kadar kaldı" ile kalsın diye plan işleri buraya taşındı.
struct MonthView: View {
    @Environment(AppState.self) private var appState

    @State private var period: EnvelopePeriod = .month
    @State private var isPlanning = false
    @State private var isShowingProjection = false

    private var currency: String { appState.currencyCode }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    rings
                    planCard
                    envelopeList
                    if !appState.targetStatuses.isEmpty { targets }
                    if appState.hasSharedCategories { settlement }
                    outlookCard
                    reports
                }
                .padding(Spacing.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(monthTitle)
            .sheet(isPresented: $isPlanning) { PlanView() }
            .sheet(isPresented: $isShowingProjection) {
                NavigationStack {
                    ProjectionView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { isShowingProjection = false } } }
                }
            }
        }
    }

    private var monthTitle: String {
        appState.cycle?.start.formatted(.dateTime.month(.wide)) ?? String(localized: "Bu ay")
    }

    // MARK: - Halkalar

    /// Apple Aktivite halkaları gibi: her zarf bir halka, içinde kalan.
    private var rings: some View {
        HStack(spacing: Spacing.m) {
            ForEach(appState.envelopeStatuses) { status in
                EnvelopeRingTile(status: status, currencyCode: currency)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var planCard: some View {
        let plan = appState.plan
        let isConfirmed = appState.month?.plan?.isConfirmed ?? false
        return Button { isPlanning = true } label: {
            Card {
                HStack(spacing: Spacing.m) {
                    Image(systemName: isConfirmed ? "checkmark.seal.fill" : "sparkles").font(.title3)
                        .foregroundStyle(isConfirmed ? Theme.accent : Theme.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isConfirmed ? "Plan onaylı" : "Bu ayın planı onaylanmadı")
                            .font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        Text(planCaption(plan, isConfirmed: isConfirmed)).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func planCaption(_ plan: SpendingPlan?, isConfirmed: Bool) -> String {
        let extras = plan?.extrasTotal ?? .zero
        if !extras.isZero { return String(localized: "Planlı ek harcama \(extras.formatted(currencyCode: currency))") }
        return isConfirmed ? String(localized: "Ek harcama yok. Dokunup değiştirebilirsin.") : String(localized: "Şablonla çalışıyor. Ek harcama varsa gir, zarfları onayla.")
    }

    private var envelopeList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Zarflar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                Spacer()
                Picker("Dönem", selection: $period) {
                    ForEach(EnvelopePeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 180)
            }
            VStack(spacing: Spacing.s) {
                ForEach(appState.envelopeStatuses) { status in
                    EnvelopeRow(status: status, period: period, currencyCode: currency)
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
                        TargetCard(status: status, currencyCode: currency)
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
                    Text(settlementText(balance)).font(Typography.headline).foregroundStyle(Theme.textPrimary)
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

    private func settlementText(_ balance: Money) -> String {
        if balance.isZero { return String(localized: "Hesap eşit") }
        if balance.isNegative { return String(localized: "Sen ona \(Money(kurus: -balance.kurus).formatted(currencyCode: currency)) borçlusun") }
        return String(localized: "O sana \(balance.formatted(currencyCode: currency)) borçlu")
    }

    // MARK: - İleriye bakış ve geçmiş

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
        return String(localized: "Birikimden \(runway.remaining.formatted(currencyCode: fund.currencyCode ?? currency)) kaldı")
    }

    private func outlookSubtitle(runway: RunwayStatus?, fund: SavingsFund?, projection: CashProjection?) -> String {
        var parts: [String] = []
        if let runway, let fund, !runway.isExhausted {
            parts.append(String(localized: "\(runway.monthsLeft) ay · ayda \(runway.monthlyDraw.formatted(currencyCode: fund.currencyCode ?? currency))"))
        }
        if let projection, let last = projection.months.last {
            if let negative = projection.firstNegative {
                parts.append(String(localized: "ilk açık \(negative.start.formatted(.dateTime.month(.wide)))"))
            } else {
                parts.append(String(localized: "\(last.start.formatted(.dateTime.month(.abbreviated).year())) sonunda \(projection.closingCash.roundedToLira.formatted(currencyCode: currency))"))
            }
        }
        return parts.joined(separator: " · ")
    }

    private var reports: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Raporlar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            VStack(spacing: 0) {
                if let live = appState.liveReport {
                    NavigationLink {
                        ReportView(report: live, currencyCode: currency, isLive: true)
                    } label: {
                        reportRow(title: "Bu ayın raporu", symbol: "chart.pie.fill")
                    }
                    Divider().overlay(Theme.line)
                }
                NavigationLink {
                    HistoryView()
                } label: {
                    reportRow(title: "Geçmiş aylar", symbol: "clock.arrow.circlepath")
                }
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private func reportRow(title: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol).foregroundStyle(Theme.accentDeep).frame(width: 24)
            Text(title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, Spacing.l).padding(.vertical, Spacing.m)
    }
}

/// Tek zarf halkası: dolgu = harcanan oranı, ortada kalan, altında ad.
struct EnvelopeRingTile: View {
    var status: EnvelopeStatus
    var currencyCode: String

    private var colors: Theme.CategoryColors { Theme.colors(for: status.envelope.colorToken) }
    private var amount: Money { status.envelope.isSavings ? status.planned : status.remaining }

    var body: some View {
        VStack(spacing: Spacing.s) {
            ProgressRing(segments: [RingSegment(id: status.id.uuidString, fraction: min(status.fraction, 1), color: status.isOver ? Theme.danger : colors.ink)], lineWidth: 10) {
                VStack(spacing: 0) {
                    Image(systemName: status.envelope.symbol).font(.caption).foregroundStyle(colors.ink)
                    Text(amount.roundedToLira.formatted(currencyCode: currencyCode))
                        .font(Typography.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(amount.isNegative || status.isOver ? Theme.danger : Theme.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, Spacing.s)
            }
            .frame(width: 96, height: 96)
            Text(status.envelope.name).font(Typography.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    MonthView().environment(PreviewData.populatedState())
}
