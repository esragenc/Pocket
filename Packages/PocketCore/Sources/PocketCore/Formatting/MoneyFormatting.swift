import Foundation

extension Money {
    /// "1.250 ₺" gibi; kuruş sıfırsa gösterilmez, değilse "80,50 ₺". Sembol her zaman sonda ve boşluklu;
    /// sistemin "₺1.250" biçimi Türkçe alışkanlığa ters.
    public func formatted(currencyCode: String = "TRY", locale: Locale = .current) -> String {
        let symbol = CurrencySymbol.symbol(for: currencyCode)
        let number = formattedPlain(locale: locale)
        // NOT: Lira alışkanlıkla sonda ("80 ₺"), sterlin/dolar/euro başta ("£80"). Eksi işareti sembolün önünde kalır.
        if currencyCode == "TRY" { return "\(number) \(symbol)" }
        if number.hasPrefix("-") { return "-\(symbol)\(number.dropFirst())" }
        return "\(symbol)\(number)"
    }

    /// Lira'ya yuvarlanmış kopya (kuruşlar atılır); özet kutuları için.
    public var roundedToLira: Money {
        Money(kurus: (kurus / 100) * 100)
    }

    /// Sadece sayı, sembolsüz: numpad ekranındaki büyük rakam için.
    public func formattedPlain(locale: Locale = .current) -> String {
        let hasFraction = kurus % 100 != 0
        return decimalValue.formatted(
            .number
                .locale(locale)
                .precision(.fractionLength(hasFraction ? 2 : 0))
        )
    }
}

/// Para birimi sembolleri. Küçük bir tablo; bilinmeyen kodlar olduğu gibi gösterilir.
public enum CurrencySymbol {
    private static let symbols: [String: String] = ["TRY": "₺", "USD": "$", "EUR": "€", "GBP": "£"]

    public static func symbol(for code: String) -> String {
        symbols[code] ?? code
    }
}

/// Numpad'den gelen "80,5" gibi metni paraya çevirir. Nokta ve virgülü eş kabul eder.
public enum MoneyParser {
    public static func parse(_ text: String) -> Money? {
        let normalized = text
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        guard !normalized.isEmpty, let decimal = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        return Money(decimal: decimal)
    }
}
