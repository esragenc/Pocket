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

    /// Binlik ayırıcısız ham metin ("1280,5"); harcama ekranındaki tuş takımı bu metni düzenler.
    public func inputText(locale: Locale = .current) -> String {
        let hasFraction = kurus % 100 != 0
        return decimalValue.formatted(
            .number
                .locale(locale)
                .grouping(.never)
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

/// Kullanıcının yazdığı metni paraya çevirir. Binlik ayırıcı atılır, ondalık ayırıcı noktaya çevrilir.
///
/// NOT: Ayırıcılar cihazın diline bağlı: Türkçede "12.000,50", İngilizcede "12,000.50". Önceden nokta hep
/// binlik sayılıyordu; İngiliz klavyesinde ondalık nokta olduğu için "80.5" → 805 oluyordu. Şimdi `Locale` sorulur.
/// Dil hangisi olursa olsun virgül de ondalık kabul edilir (Türkçe alışkanlık), binlik ayırıcı dışındaysa.
public enum MoneyParser {
    public static func parse(_ text: String, locale: Locale = .current) -> Money? {
        let grouping = locale.groupingSeparator ?? "."
        let decimal = locale.decimalSeparator ?? ","
        var normalized = commaAsDecimalIfObvious(text.trimmingCharacters(in: .whitespaces), grouping: grouping, decimal: decimal)
        normalized = normalized.replacingOccurrences(of: grouping, with: "")
        normalized = normalized.replacingOccurrences(of: decimal, with: ".")
        if decimal != "," { normalized = normalized.replacingOccurrences(of: ",", with: ".") }
        guard !normalized.isEmpty, let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        return Money(decimal: value)
    }

    /// İngilizce dilde virgül binlik ayırıcıdır ama Türk alışkanlığıyla yazılan "80,5" ondalıktır:
    /// tek virgül ve ardından 1-2 rakam varsa ("12,000" değil) ondalık sayılır.
    static func commaAsDecimalIfObvious(_ text: String, grouping: String, decimal: String) -> String {
        guard grouping == ",", decimal != ",", !text.contains(decimal) else { return text }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[1].count), parts[1].allSatisfy(\.isNumber) else { return text }
        return parts[0] + decimal + parts[1]
    }
}

/// Yazarken canlı biçimlendirme: "12000" → "12.000", "12000,5" → "12.000,5". Ondalık kısım olduğu gibi kalır,
/// böylece kullanıcı "12.000," yazmanın ortasındayken virgülü kaybetmez.
///
/// NOT: Alandaki metni biz biçimlediğimiz için içindeki binlik ayırıcılar her zaman bizimdir. Önceden İngilizce
/// dilde "12,345" sondan silinince kalan "12,34" ondalık sanılıyor ve "12.34"e dönüp kilitleniyordu.
/// Artık diğer ayırıcı yalnızca az önce yazılmışsa (metnin sonundaysa) ve henüz ondalık yoksa ondalık sayılır.
public enum MoneyInputFormatter {
    public static func format(_ raw: String, locale: Locale = .current) -> String {
        let grouping = locale.groupingSeparator ?? "."
        let decimal = locale.decimalSeparator ?? ","
        var text = justTypedDecimal(raw, grouping: grouping, decimal: decimal)
        text = text.replacingOccurrences(of: grouping, with: "")
        let isNegative = text.hasPrefix("-")
        if isNegative { text.removeFirst() }
        let parts = text.split(separator: Character(decimal), maxSplits: 1, omittingEmptySubsequences: false)
        let digits = parts.first.map { $0.filter(\.isNumber) } ?? ""
        guard !digits.isEmpty else { return raw.isEmpty ? "" : (isNegative ? "-" : "") + (parts.count > 1 ? decimal + String(parts[1].filter(\.isNumber)) : "") }
        let grouped = groupThousands(String(digits), separator: grouping)
        let fraction = parts.count > 1 ? decimal + String(parts[1].filter(\.isNumber).prefix(2)) : ""
        return (isNegative ? "-" : "") + grouped + fraction
    }

    /// Klavye cihaz dilinden farklıysa ondalık tuşu "." ya da "," olabilir. Metnin sonundaki bu tuş,
    /// binlik ayırıcıyla aynı karakter olsa bile ondalığa çevrilir: "1.234." → "1.234,".
    static func justTypedDecimal(_ text: String, grouping: String, decimal: String) -> String {
        let alternate = decimal == "," ? "." : ","
        guard text.hasSuffix(alternate), !text.contains(decimal) else { return text }
        return String(text.dropLast(alternate.count)) + decimal
    }

    private static func groupThousands(_ digits: String, separator: String) -> String {
        let trimmed = String(digits.drop { $0 == "0" })
        let integer = trimmed.isEmpty ? "0" : trimmed
        var result = ""
        for (index, character) in integer.reversed().enumerated() {
            if index > 0, index % 3 == 0 { result.append(contentsOf: separator.reversed()) }
            result.append(character)
        }
        return String(result.reversed())
    }
}

/// Kur metni: "1 £ = 66,49 ₺". Büyük kurda iki, küçükte dört ondalık; "1,1943 $" gibi kurlar da okunur kalır.
public enum RateFormatting {
    public static func label(_ rate: ReadableRate, locale: Locale = .current) -> String {
        "1 \(CurrencySymbol.symbol(for: rate.unitCode)) = \(value(rate.value, locale: locale)) \(CurrencySymbol.symbol(for: rate.quoteCode))"
    }

    /// Sadece sayı, binlik ayırıcısız; elle kur girilen alanda da bu kullanılır.
    public static func value(_ value: Decimal, locale: Locale = .current) -> String {
        value.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...(value >= 10 ? 2 : 4))))
    }
}
