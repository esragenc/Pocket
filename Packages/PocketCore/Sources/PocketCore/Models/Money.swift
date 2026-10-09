import Foundation

/// Para tutarı. Kuruş cinsinden tam sayı tutar; ondalık hata yok, JSON'da platform bağımsız.
///
/// NOT: `struct` değer tipidir: kopyalanır, paylaşılmaz, `let` ile gerçekten değişmez olur.
/// TypeScript'te `{ kurus: number }` nesnesi referansla dolaşırken Swift'te struct her atamada kopyalanır.
/// Model katmanının tamamı struct'tır; `class` sadece paylaşılan durum (AppState) için kullanılır.
public struct Money: Hashable, Codable, Sendable {
    public var kurus: Int

    public init(kurus: Int) {
        self.kurus = kurus
    }

    /// Lira cinsinden kurar; `Money(lira: 80)` → 8000 kuruş.
    public init(lira: Int) {
        self.kurus = lira * 100
    }

    /// Ondalıklı girişten kurar; kullanıcı "80,5" yazarsa 8050 kuruş.
    public init(decimal: Decimal) {
        let scaled = NSDecimalNumber(decimal: decimal * 100)
        self.kurus = scaled.rounding(accordingToBehavior: nil).intValue
    }

    public static let zero = Money(kurus: 0)

    public var decimalValue: Decimal {
        Decimal(kurus) / 100
    }

    public var isZero: Bool { kurus == 0 }
    public var isNegative: Bool { kurus < 0 }
}

// NOT: `extension` ile bir tipe sonradan davranış eklenir; operatörler de böyle tanımlanır.
// Böylece `a + b` yazabiliriz ve `kurus` alanını her yerde elle toplamayız.
extension Money {
    public static func + (lhs: Money, rhs: Money) -> Money { Money(kurus: lhs.kurus + rhs.kurus) }
    public static func - (lhs: Money, rhs: Money) -> Money { Money(kurus: lhs.kurus - rhs.kurus) }
    public static func += (lhs: inout Money, rhs: Money) { lhs = lhs + rhs }

    /// Tutarı `count` parçaya böler; kalan kuruşlar ilk parçalara dağıtılır, toplam korunur.
    public func split(into count: Int) -> [Money] {
        guard count > 0 else { return [] }
        let base = kurus / count
        let remainder = kurus % count
        return (0..<count).map { index in
            Money(kurus: base + (index < remainder ? 1 : 0))
        }
    }

    /// Tutarın yüzdesi; `Money(lira: 100).percent(20)` → 20 lira.
    public func percent(_ value: Int) -> Money {
        Money(kurus: kurus * value / 100)
    }
}

extension Money: Comparable {
    public static func < (lhs: Money, rhs: Money) -> Bool { lhs.kurus < rhs.kurus }
}

extension Sequence where Element == Money {
    public func sum() -> Money {
        reduce(.zero, +)
    }
}
