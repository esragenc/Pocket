import Foundation

/// Maaş gününden maaş gününe bir bütçe dönemi. Dosya adı ve rapor anahtarı olarak `id` kullanılır.
public struct Cycle: Hashable, Codable, Sendable {
    /// Başlangıç gününün yılı ve ayı, örn. "2026-10". Dosya adı olarak da bu kullanılır.
    public var id: String
    /// Döngünün ilk günü, 00:00.
    public var start: Date
    /// Döngünün bittiği an (dahil değil): bir sonraki maaş günü 00:00.
    public var end: Date

    // NOT: Takvim hep parametre, içeride `Calendar.current` yok. Test farklı saat dilimiyle çalıştığında
    // yaz saati geçişleri gün sayısını bir eksik hesaplattı; hata bu kuralı koyarak çözüldü.
    public func dayCount(calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    public func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    /// Bugün dahil kalan gün sayısı. Döngü dışındaysa 0.
    public func daysRemaining(from date: Date, calendar: Calendar = .current) -> Int {
        guard contains(date) else { return 0 }
        let startOfToday = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: end).day ?? 0
    }

    /// Döngü içinde kaçıncı gün (1'den başlar).
    public func dayIndex(of date: Date, calendar: Calendar = .current) -> Int {
        let startOfDay = calendar.startOfDay(for: date)
        return (calendar.dateComponents([.day], from: start, to: startOfDay).day ?? 0) + 1
    }
}

/// Maaş gününe göre döngü hesaplayan saf fonksiyonlar.
///
/// NOT: Tüm fonksiyonlar `calendar` ve `date` parametresi alır, içeride `Date()` çağırmaz.
/// Bu "bağımlılığı dışarıdan ver" ilkesi testleri deterministik yapar: 31 Ocak'ı taklit edebiliriz.
public struct SalaryCycle: Sendable {
    public var salaryDay: Int
    public var calendar: Calendar

    public init(salaryDay: Int, calendar: Calendar = .current) {
        self.salaryDay = min(max(salaryDay, 1), 31)
        self.calendar = calendar
    }

    /// Verilen tarihi kapsayan döngü.
    public func cycle(containing date: Date) -> Cycle {
        let startOfDay = calendar.startOfDay(for: date)
        let thisMonthStart = salaryDate(inMonthOf: startOfDay)
        let start: Date
        if startOfDay >= thisMonthStart {
            start = thisMonthStart
        } else {
            let previousMonth = calendar.date(byAdding: .month, value: -1, to: startOfDay) ?? startOfDay
            start = salaryDate(inMonthOf: previousMonth)
        }
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: start) ?? start
        let end = salaryDate(inMonthOf: nextMonth)
        return Cycle(id: Self.identifier(for: start, calendar: calendar), start: start, end: end)
    }

    /// Bir sonraki döngü; projeksiyon ay ay ilerlerken kullanır.
    public func nextCycle(after cycle: Cycle) -> Cycle {
        self.cycle(containing: cycle.end)
    }

    /// Bir önceki döngü; raporlar ve kıyas için.
    public func previousCycle(before cycle: Cycle) -> Cycle {
        let dayBefore = calendar.date(byAdding: .day, value: -1, to: cycle.start) ?? cycle.start
        return self.cycle(containing: dayBefore)
    }

    /// O ayın maaş günü; ay kısaysa (örn. 31 Şubat yok) ayın son gününe çekilir.
    private func salaryDate(inMonthOf date: Date) -> Date {
        var components = calendar.dateComponents([.year, .month], from: date)
        let daysInMonth = calendar.range(of: .day, in: .month, for: date)?.count ?? 28
        components.day = min(salaryDay, daysInMonth)
        components.hour = 0
        components.minute = 0
        components.second = 0
        return calendar.date(from: components) ?? date
    }

    static func identifier(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0)
    }
}
