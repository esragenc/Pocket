import SwiftUI
import PocketCore

/// Bir kaydın geçerli olduğu ayları seçtiren iki satır: başlangıç ("Baştan beri" ya da bir ay) ve bitiş
/// ("Süresiz" ya da bir ay). Form içinde kullanılır; "okul Şubat'a kadar", "maaş Kasım'dan".
///
/// NOT: Seçim değeri `String?`; nil "sınır yok" demek. Picker'da nil'i taşımak için `tag(String?.none)` kullanılır,
/// yoksa tip uyuşmaz ve seçim hiç değişmez. SwiftUI'nin sık rastlanan tuzağı.
struct PeriodPickerRows: View {
    @Environment(AppState.self) private var appState
    @Binding var period: ActivePeriod
    /// Kaç ay ileriye seçenek sunulsun.
    var horizon: Int = 24

    private var cycles: [Cycle] { appState.upcomingCycles(horizon) }

    var body: some View {
        Picker("Başlangıç", selection: $period.startCycleID) {
            Text("Baştan beri").tag(String?.none)
            ForEach(cycles, id: \.id) { cycle in
                Text(PeriodLabel.month(cycle.start)).tag(String?.some(cycle.id))
            }
        }
        Picker("Bitiş", selection: $period.endCycleID) {
            Text("Süresiz").tag(String?.none)
            ForEach(cycles, id: \.id) { cycle in
                Text(PeriodLabel.month(cycle.start)).tag(String?.some(cycle.id))
            }
        }
    }
}

/// Dönem ve gelir türü için kısa etiketler; listelerde satır altına yazılır.
enum PeriodLabel {
    static func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }

    /// "Ek gelir · Kasım 2026'dan itibaren" gibi; her şey varsayılansa nil (satır sade kalsın).
    @MainActor
    static func caption(kind: IncomeSource.Kind? = nil, period: ActivePeriod, appState: AppState) -> String? {
        var parts: [String] = []
        if kind == .extra { parts.append(String(localized: "Ek gelir")) }
        if let text = periodText(period, appState: appState) { parts.append(text) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @MainActor
    static func periodText(_ period: ActivePeriod, appState: AppState) -> String? {
        let start = period.startCycleID.flatMap(appState.cycleStart(for:)).map(month)
        let end = period.endCycleID.flatMap(appState.cycleStart(for:)).map(month)
        switch (start, end) {
        case (nil, nil): return nil
        case (let start?, nil): return String(localized: "\(start) itibarıyla")
        case (nil, let end?): return String(localized: "\(end) sonuna kadar")
        case (let start?, let end?) where start == end: return String(localized: "Sadece \(start)")
        case (let start?, let end?): return String(localized: "\(start) – \(end)")
        }
    }
}
