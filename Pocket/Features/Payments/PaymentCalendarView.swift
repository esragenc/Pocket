import SwiftUI
import PocketCore

/// Döngünün takvim görünümü: günler ızgarada, ödemesi olan günlerde renkli nokta. Güne dokununca liste.
///
/// NOT: Izgara `LazyVGrid` ile 7 sütun. Günler döngünün başından sonuna üretilir; takvim ayı değil,
/// maaş döngüsü gösterilir (15 Eylül – 14 Ekim gibi). İlk hücre haftanın gününe göre kaydırılır.
struct PaymentCalendarView: View {
    var cycle: Cycle
    var payments: [PaymentDue]
    var currencyCode: String

    @State private var selectedDay: Date?
    private let calendar = Calendar.current

    private var days: [Date] {
        var result: [Date] = []
        var cursor = cycle.start
        while cursor < cycle.end {
            result.append(cursor)
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? cycle.end
        }
        return result
    }

    private var leadingBlanks: Int {
        let weekday = calendar.component(.weekday, from: cycle.start)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    private func payments(on day: Date) -> [PaymentDue] {
        payments.filter { calendar.isDate($0.dueDate, inSameDayAs: day) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol).font(Typography.label).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 7), spacing: Spacing.xs) {
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }
            if let selectedDay {
                let list = payments(on: selectedDay)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    if list.isEmpty {
                        Text("Ödeme yok").font(Typography.callout).foregroundStyle(Theme.textSecondary)
                    }
                    ForEach(list) { payment in
                        HStack {
                            Image(systemName: payment.isPaid ? "checkmark.circle.fill" : "circle").foregroundStyle(payment.isPaid ? Theme.accent : Theme.textSecondary)
                            Text(payment.title).font(Typography.callout).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(payment.amount.formatted(currencyCode: currencyCode)).font(Typography.callout).monospacedDigit()
                        }
                    }
                }
                .padding(Spacing.m)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(Spacing.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .animation(.snappy, value: selectedDay)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    private func dayCell(_ day: Date) -> some View {
        let dayPayments = payments(on: day)
        let isToday = calendar.isDateInToday(day)
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        return Button {
            selectedDay = isSelected ? nil : day
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(Typography.caption.weight(isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Theme.accentDeep : Theme.textPrimary)
                HStack(spacing: 2) {
                    ForEach(dayPayments.prefix(3)) { payment in
                        Circle().fill(dotColor(payment)).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(isSelected ? Theme.accentSoft : (isToday ? Theme.surfaceRaised : Color.clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func dotColor(_ payment: PaymentDue) -> Color {
        if payment.isPaid { return Theme.accent }
        switch payment.status(on: .now) {
        case .overdue: return Theme.danger
        case .dueSoon: return Theme.warning
        default: return payment.isDebt ? Theme.colors(for: .oxblood).ink : Theme.textSecondary
        }
    }
}
