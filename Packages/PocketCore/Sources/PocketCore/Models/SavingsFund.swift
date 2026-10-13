import Foundation

/// Toplu birikim: düzenli maaşı olmayan (ya da maaşa ek olarak birikimden yiyen) kullanıcı için.
/// "Elimde 12.000 £ var, 10 ay idare edecek" → her döngüye 1.200 £ gelir gibi düşer.
///
/// NOT: Birikim bir "gelir kaynağı" değil, bir stok. Bu yüzden `IncomeSource` listesine girmez;
/// aylık payı (`monthlyDraw`) gelir toplamına eklenir, kalan tutar döngü sayısına göre azalır.
public struct SavingsFund: Hashable, Codable, Sendable {
    /// Plan başladığındaki toplam.
    public var total: Money
    /// nil ise ana para birimi.
    public var currencyCode: String?
    /// Planın başladığı döngü, örn. "2026-10". Kalan hesabı bu noktadan sayar.
    public var startCycleID: String
    /// Birikim kaç döngü idare edecek (1...).
    public var plannedMonths: Int

    public init(total: Money, currencyCode: String? = nil, startCycleID: String, plannedMonths: Int) {
        self.total = total
        self.currencyCode = currencyCode
        self.startCycleID = startCycleID
        self.plannedMonths = max(plannedMonths, 1)
    }

    /// Her döngüde bütçeye giren pay, birikimin kendi para biriminde.
    public var monthlyDraw: Money {
        Money(kurus: total.kurus / plannedMonths)
    }
}
