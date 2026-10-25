import Foundation

/// Desteklenen para birimleri ve sembolleri. Ana para birimi profilde; diğerleri kurla çevrilir.
public enum Currency {
    public static let supported: [String] = ["GBP", "TRY", "EUR", "USD"]

    public static func symbol(for code: String) -> String {
        CurrencySymbol.symbol(for: code)
    }

    public static func name(for code: String) -> String {
        switch code {
        case "GBP": "İngiliz Sterlini"
        case "TRY": "Türk Lirası"
        case "EUR": "Euro"
        case "USD": "ABD Doları"
        default: code
        }
    }

    /// Kredi kartı için ülke standardı aylık faiz (yüzde). Kullanıcı bankadan öğrenemezse bu kullanılır.
    /// TRY: TCMB azami kart faizi, Ekim 2026 (aylık %3,75). GBP: tipik temsili APR %24,9 → aylık ≈ %2,1.
    /// EUR: ortalama kart faizi ≈ %19 yıllık → %1,6. USD: ortalama APR ≈ %24 → %2,0. Kaba ama sıfırdan iyi.
    public static func defaultCardMonthlyRatePercent(for code: String) -> Decimal {
        switch code {
        case "TRY": 3.75
        case "GBP": 2.1
        case "EUR": 1.6
        case "USD": 2.0
        default: 2.0
        }
    }

    /// Cihazın bölgesine göre makul varsayılan: İngiltere'de GBP, Türkiye'de TRY.
    public static func defaultCode(for locale: Locale = .current) -> String {
        let code = locale.currency?.identifier ?? "TRY"
        return supported.contains(code) ? code : "TRY"
    }
}

/// Kur tablosu ve çevirici. Kur "1 ana birim = X yabancı" olarak saklanır (1 GBP = 55 TRY → rates["TRY"] = 55).
///
/// NOT: Kurlar Frankfurter'dan çekilir ya da elle girilir. Yabancı tutar ana birime
/// bölerek çevrilir, kuruş hassasiyetinde yuvarlanır.
public struct CurrencyConverter: Hashable, Codable, Sendable {
    public var baseCode: String
    public var rates: [String: Decimal]

    public init(baseCode: String, rates: [String: Decimal] = [:]) {
        self.baseCode = baseCode
        self.rates = rates
    }

    public func rate(for code: String) -> Decimal? {
        code == baseCode ? 1 : rates[code]
    }

    /// Yabancı para → ana para. Kur yoksa tutar olduğu gibi döner (en azından kaybolmaz).
    public func toBase(_ amount: Money, from code: String?) -> Money {
        guard let code, code != baseCode, let rate = rates[code], rate > 0 else { return amount }
        return Money(decimal: amount.decimalValue / rate)
    }

    /// Ana para → yabancı para; gösterim için.
    public func fromBase(_ amount: Money, to code: String) -> Money {
        guard code != baseCode, let rate = rates[code], rate > 0 else { return amount }
        return Money(decimal: amount.decimalValue * rate)
    }

    public var hasForeignRates: Bool {
        rates.contains { $0.key != baseCode && $0.value > 0 }
    }

    /// Kuru okunur yönde verir: 1'den küçük kur ters çevrilir. "1 ₺ = 0,015 £" yerine "1 £ = 66,49 ₺".
    /// Kur yoksa nil.
    public func readableRate(for code: String) -> ReadableRate? {
        guard code != baseCode, let rate = rates[code], rate > 0 else { return nil }
        if rate >= 1 { return ReadableRate(unitCode: baseCode, quoteCode: code, value: rate) }
        return ReadableRate(unitCode: code, quoteCode: baseCode, value: 1 / rate)
    }
}

/// "1 `unitCode` = `value` `quoteCode`". Kur ekranda böyle gösterilir ve elle böyle girilir.
public struct ReadableRate: Hashable, Sendable {
    public var unitCode: String
    public var quoteCode: String
    public var value: Decimal

    public init(unitCode: String, quoteCode: String, value: Decimal) {
        self.unitCode = unitCode
        self.quoteCode = quoteCode
        self.value = value
    }

    /// Saklanan biçime ("1 ana birim = X yabancı") çevirir; değer sıfır ya da eksiyse nil.
    public func storedRate(baseCode: String) -> Decimal? {
        guard value > 0 else { return nil }
        return unitCode == baseCode ? value : 1 / value
    }
}
