import SwiftUI
import WidgetKit
import AppIntents
import PocketCore

// NOT: Widget uzantısı ayrı bir süreçtir; kendi `@main`'i vardır ve bir `WidgetBundle` ile
// birden fazla widget sunar. Veriyi `TimelineProvider` sağlar: sistem "şu an ne göstereyim" diye sorar,
// biz dosyadan hesaplayıp bir veya birkaç zaman noktası döneriz.

@main
struct PocketWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockScreenWidget()
        if #available(iOS 18.0, *) {
            AddExpenseControl()
        }
    }
}

struct SnapshotEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        Task { completion(SnapshotEntry(date: .now, snapshot: context.isPreview ? .placeholder : await WidgetSnapshot.load())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        Task {
            let entry = SnapshotEntry(date: .now, snapshot: await WidgetSnapshot.load())
            // Gece yarısı "bugün kalan" değişir; o ana kadar bu giriş geçerli.
            let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
            completion(Timeline(entries: [entry], policy: .after(midnight)))
        }
    }
}

// MARK: - Ana ekran widget'ı

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: SnapshotProvider()) { entry in
            TodayWidgetView(snapshot: entry.snapshot)
                .containerBackground(Theme.background, for: .widget)
        }
        .configurationDisplayName("Bugün kalan")
        .description("Bugün harcayabileceğin tutar ve hızlı şablonlar.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var snapshot: WidgetSnapshot

    var body: some View {
        if !snapshot.isOnboarded {
            VStack(spacing: Spacing.s) {
                Image(systemName: "wallet.pass.fill").font(.title).foregroundStyle(Theme.accentDeep)
                Text("Pocket'ı aç ve kurulumu bitir").font(Typography.caption).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            }
        } else {
            HStack(spacing: Spacing.l) {
                hero
                if family == .systemMedium { templates }
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(snapshot.isRedMode ? "Aylık açık" : "Bugün kalan")
                .font(Typography.label).textCase(.uppercase)
                .foregroundStyle(snapshot.isRedMode ? Theme.danger : Theme.textSecondary)
            Text((snapshot.isRedMode ? snapshot.shortfall : snapshot.todayAllowance).formatted(currencyCode: snapshot.currencyCode))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                .foregroundStyle(snapshot.isRedMode || snapshot.todayAllowance.isNegative ? Theme.danger : Theme.accentDeep)
            Spacer(minLength: 0)
            miniRing
            Text("\(snapshot.daysRemaining) gün kaldı").font(Typography.label).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // NOT: `widgetURL` tüm widget'a dokununca açılacak deep link; uygulama bunu yakalayıp numpad'i açar.
        .widgetURL(DeepLink.addExpense())
    }

    private var miniRing: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(Theme.accent).frame(width: geometry.size.width * snapshot.spentFraction)
            }
        }
        .frame(height: 6)
    }

    private var templates: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Hızlı ekle").font(Typography.label).textCase(.uppercase).foregroundStyle(Theme.textSecondary)
            if snapshot.templates.isEmpty {
                Text("Uygulamada şablon ekle").font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            ForEach(snapshot.templates.prefix(3)) { template in
                let colors = Theme.colors(for: template.colorToken)
                // NOT: `Button(intent:)` widget'ı etkileşimli yapar (iOS 17+); uygulama açılmadan intent çalışır.
                Button(intent: AddQuickTemplateIntent(templateID: template.id)) {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: template.symbol).font(.caption2.weight(.semibold))
                        Text(template.title).font(Typography.label).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(template.amount.formattedPlain()).font(Typography.label).monospacedDigit()
                    }
                    .padding(.horizontal, Spacing.s).padding(.vertical, 6)
                    .background(colors.fill, in: Capsule())
                    .foregroundStyle(colors.ink)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Kilit ekranı

struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockScreenWidget", provider: SnapshotProvider()) { entry in
            LockScreenView(snapshot: entry.snapshot)
                .containerBackground(.clear, for: .widget)
                .widgetURL(DeepLink.addExpense())
        }
        .configurationDisplayName("Bugün kalan")
        .description("Kilit ekranında bugün harcayabileceğin tutar.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenView: View {
    @Environment(\.widgetFamily) private var family
    var snapshot: WidgetSnapshot

    private var amountText: String { snapshot.todayAllowance.formattedPlain() }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: 1 - snapshot.spentFraction) {
                Image(systemName: "wallet.pass.fill")
            } currentValueLabel: {
                Text(amountText).font(.system(size: 12, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryInline:
            Text("Bugün \(amountText) ₺")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text("Bugün kalan").font(.caption2).textCase(.uppercase)
                Text("\(amountText) ₺").font(.system(.title3, design: .rounded).weight(.bold))
                Text("\(snapshot.daysRemaining) gün kaldı").font(.caption2)
            }
        }
    }
}

// MARK: - Control Center (iOS 18)

@available(iOS 18.0, *)
struct AddExpenseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "AddExpenseControl") {
            // NOT: ControlWidgetButton bir OpenIntent ile uygulamayı belirli bir ekranda açar.
            ControlWidgetButton(action: OpenAddExpenseIntent()) {
                Label("Harcama ekle", systemImage: "minus.circle.fill")
            }
        }
        .displayName("Harcama ekle")
        .description("Pocket'ta numpad'i açar.")
    }
}

