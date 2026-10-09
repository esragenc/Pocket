import SwiftUI
import Charts
import PocketCore

/// Ay raporu: plan ve gerçek, zarflar, en çok harcanan kategoriler, geçen ayla kıyas, ödemeler, borç ilerlemesi.
///
/// NOT: `Charts` Apple'ın grafik çerçevesi (iOS 16+). `SectorMark` ile halka grafik, `BarMark` ile çubuk;
/// veri `Identifiable` dizisinden gelir, renkleri `foregroundStyle` ile biz veririz.
struct ReportView: View {
    var report: MonthlyReport
    var currencyCode: String
    var isLive = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                headline
                donut
                envelopesSection
                categoriesSection
                paymentsAndDebt
            }
            .padding(Spacing.l)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        guard let date = cycleDate else { return report.cycleID }
        return date.formatted(.dateTime.month(.wide).year())
    }

    private var cycleDate: Date? {
        let parts = report.cycleID.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: 1))
    }

    private var headline: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if isLive {
                    Text("Şu ana kadar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                }
                HStack(alignment: .firstTextBaseline) {
                    AmountText(amount: report.spent, currencyCode: currencyCode, font: Typography.hero)
                    Text("/ \(report.available.formatted(currencyCode: currencyCode))").font(Typography.callout).foregroundStyle(Theme.textSecondary)
                }
                HStack(spacing: Spacing.s) {
                    StatTile(title: isLive ? "Kalan" : "Devreden", value: report.carryOver.formatted(currencyCode: currencyCode), tint: report.carryOver.isNegative ? Theme.danger : Theme.accentDeep)
                    StatTile(title: "Birikim", value: report.savedThisMonth.formatted(currencyCode: currencyCode))
                    StatTile(title: "Harcama", value: "\(report.expenseCount)")
                }
                if let change = report.changeFromPrevious {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: change.isNegative ? "arrow.down.right" : "arrow.up.right")
                        Text(change.isNegative
                             ? "Geçen aydan \(Money(kurus: -change.kurus).formatted(currencyCode: currencyCode)) az"
                             : "Geçen aydan \(change.formatted(currencyCode: currencyCode)) fazla")
                    }
                    .font(Typography.caption)
                    .foregroundStyle(change.isNegative ? Theme.accentDeep : Theme.warning)
                }
            }
        }
    }

    private var donut: some View {
        Group {
            if !report.topCategories.isEmpty {
                Chart(report.topCategories, id: \.categoryID) { line in
                    SectorMark(angle: .value("Tutar", Double(line.total.kurus)), innerRadius: .ratio(0.62), angularInset: 2)
                        .cornerRadius(6)
                        .foregroundStyle(Theme.colors(for: line.colorToken).ink)
                }
                .frame(height: 200)
                .chartBackground { _ in
                    VStack(spacing: 2) {
                        Text("En çok").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                        Text(report.topCategories.first?.name ?? "").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    }
                }
            }
        }
    }

    private var envelopesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Zarflar · plan ve gerçek").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            ForEach(report.envelopes, id: \.name) { line in
                let colors = Theme.colors(for: line.colorToken)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack {
                        Text(line.name).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(line.isSavings ? line.planned.formatted(currencyCode: currencyCode) : "\(line.spent.formatted(currencyCode: currencyCode)) / \(line.planned.formatted(currencyCode: currencyCode))")
                            .font(Typography.caption).monospacedDigit()
                            .foregroundStyle(line.spent > line.planned ? Theme.danger : Theme.textSecondary)
                    }
                    if !line.isSavings {
                        GeometryReader { geometry in
                            let fraction = line.planned.kurus > 0 ? min(Double(line.spent.kurus) / Double(line.planned.kurus), 1) : 0
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.line)
                                Capsule().fill(line.spent > line.planned ? Theme.danger : colors.ink).frame(width: geometry.size.width * fraction)
                            }
                        }
                        .frame(height: 6)
                    }
                }
                .padding(Spacing.m)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    private var categoriesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("En çok harcanan").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            if report.topCategories.isEmpty {
                Text("Bu ay harcama yok.").font(Typography.callout).foregroundStyle(Theme.textSecondary)
            }
            VStack(spacing: 0) {
                ForEach(report.topCategories, id: \.categoryID) { line in
                    let colors = Theme.colors(for: line.colorToken)
                    HStack(spacing: Spacing.m) {
                        Image(systemName: line.symbol).font(.callout.weight(.semibold)).frame(width: 36, height: 36)
                            .background(colors.fill, in: Circle()).foregroundStyle(colors.ink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.name).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                            Text("\(line.count) harcama").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text(line.total.formatted(currencyCode: currencyCode)).font(Typography.headline).monospacedDigit().foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, Spacing.l).padding(.vertical, Spacing.m)
                    if line.categoryID != report.topCategories.last?.categoryID { Divider().overlay(Theme.line) }
                }
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private var paymentsAndDebt: some View {
        HStack(spacing: Spacing.s) {
            StatTile(title: "Ödemeler", value: "\(report.paidPayments) / \(report.totalPayments)", tint: report.paidPayments == report.totalPayments ? Theme.accentDeep : Theme.warning)
            if let start = report.debtAtStart {
                let delta = start - report.debtAtEnd
                StatTile(title: "Borç", value: (delta.isNegative ? "+" : "−") + Money(kurus: abs(delta.kurus)).formatted(currencyCode: currencyCode), tint: delta.isNegative ? Theme.danger : Theme.accentDeep)
            } else {
                StatTile(title: "Toplam borç", value: report.debtAtEnd.formatted(currencyCode: currencyCode))
            }
        }
    }
}

/// Geçmiş aylar: her döngü için rapor. Rapor yoksa dosyadan anında üretilir.
struct HistoryView: View {
    @Environment(AppState.self) private var appState
    @State private var reports: [MonthlyReport] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if reports.isEmpty {
                ContentUnavailableView("Henüz geçmiş ay yok", systemImage: "calendar", description: Text("İlk döngü kapanınca raporu burada görürsün."))
            } else {
                List(reports, id: \.cycleID) { report in
                    NavigationLink {
                        ReportView(report: report, currencyCode: appState.currencyCode)
                    } label: {
                        HStack {
                            Text(monthTitle(report.cycleID)).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(report.spent.formatted(currencyCode: appState.currencyCode)).monospacedDigit().foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .listRowBackground(Theme.surface)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Geçmiş")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            reports = await appState.pastReports()
            isLoading = false
        }
    }

    private func monthTitle(_ cycleID: String) -> String {
        let parts = cycleID.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)) else { return cycleID }
        return date.formatted(.dateTime.month(.wide).year())
    }
}

#Preview {
    NavigationStack {
        ReportView(report: PreviewData.sampleReport, currencyCode: "TRY", isLive: true)
    }
}
