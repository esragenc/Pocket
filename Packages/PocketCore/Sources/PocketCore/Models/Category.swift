import Foundation

/// Harcama kategorisi. Renk ve ikon birer isimdir; gerçek Color/Image UI katmanında çözülür.
/// Böylece PocketCore SwiftUI'ya bağımlı olmaz ve aynı veri Android'de de anlam taşır.
public struct SpendingCategory: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    /// SF Symbol adı, örn. "cup.and.saucer.fill".
    public var symbol: String
    /// Tasarım sistemindeki renk anahtarı, örn. "caramel". Palet listesi `CategoryColorToken` içinde.
    public var colorToken: CategoryColorToken
    public var sortOrder: Int
    /// "Market'e bu ay 4.000" gibi hedef; yoksa nil.
    public var target: CategoryTarget?
    /// Ortak kategori kuralı; nil ise harcamanın tamamı benim.
    public var sharing: SharingRule?

    public init(id: UUID = UUID(), name: String, symbol: String, colorToken: CategoryColorToken, sortOrder: Int, target: CategoryTarget? = nil, sharing: SharingRule? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.colorToken = colorToken
        self.sortOrder = sortOrder
        self.target = target
        self.sharing = sharing
    }

    // NOT: Yeni alanlar eski dosyada yok; `decodeIfPresent` ile nil kabul edilir.
    private enum CodingKeys: String, CodingKey { case id, name, symbol, colorToken, sortOrder, target, sharing }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            symbol: try c.decode(String.self, forKey: .symbol),
            colorToken: try c.decode(CategoryColorToken.self, forKey: .colorToken),
            sortOrder: try c.decode(Int.self, forKey: .sortOrder),
            target: try c.decodeIfPresent(CategoryTarget.self, forKey: .target),
            sharing: try c.decodeIfPresent(SharingRule.self, forKey: .sharing)
        )
    }
}

/// Kategori hedefi: aylık tekrar eden ya da sadece belirli bir döngü için.
public struct CategoryTarget: Hashable, Codable, Sendable {
    public enum Recurrence: Hashable, Codable, Sendable {
        case monthly
        case once(cycleID: String)
    }

    public var amount: Money
    public var recurrence: Recurrence

    public init(amount: Money, recurrence: Recurrence) {
        self.amount = amount
        self.recurrence = recurrence
    }

    /// Bu döngüde geçerli mi.
    public func applies(to cycleID: String) -> Bool {
        switch recurrence {
        case .monthly: true
        case .once(let id): id == cycleID
        }
    }
}

/// Ortak kategori: harcamanın yüzde kaçı benim. İki kişi için 50.
public struct SharingRule: Hashable, Codable, Sendable {
    public var myPercent: Int

    public init(myPercent: Int = 50) {
        self.myPercent = min(max(myPercent, 1), 99)
    }
}

/// Paletteki kategori renkleri. UI tarafı her anahtar için açık/koyu çift tanımlar.
///
/// NOT: `enum ...: String, CaseIterable` TypeScript'teki string union'ın güçlü hali.
/// `Codable` olduğu için JSON'a "caramel" gibi düz string yazılır; `CaseIterable` ile `allCases` listelenir.
public enum CategoryColorToken: String, CaseIterable, Codable, Sendable {
    case mauve, blossom, pastelBlue, wedgewood, pond, caramel, terracotta, cognac, oxblood, burgundy, classicBlue, pinkLavender, courtBlue, sage
}

extension SpendingCategory {
    /// İlk açılışta kurulan varsayılan set. Kullanıcı sonradan değiştirir.
    ///
    /// NOT: Kimlikler sabit. `UUID()` her çağrıda yeni değer üretir; ilk sürümde bu yüzden
    /// uygulama yeniden açılınca harcamalar kategorisini bulamadı. Sabit kimlik hem bu hatayı
    /// çözer hem de ileride "Kahve" kategorisine widget'tan güvenle referans vermeyi sağlar.
    public static let defaults: [SpendingCategory] = [
        SpendingCategory(id: .fixed(1), name: "Market", symbol: "cart.fill", colorToken: .pond, sortOrder: 0),
        SpendingCategory(id: .fixed(2), name: "Yemek", symbol: "fork.knife", colorToken: .blossom, sortOrder: 1),
        SpendingCategory(id: .fixed(3), name: "Kahve", symbol: "cup.and.saucer.fill", colorToken: .caramel, sortOrder: 2),
        SpendingCategory(id: .fixed(4), name: "Ulaşım", symbol: "tram.fill", colorToken: .pastelBlue, sortOrder: 3),
        SpendingCategory(id: .fixed(5), name: "Fatura", symbol: "doc.text.fill", colorToken: .wedgewood, sortOrder: 4),
        SpendingCategory(id: .fixed(6), name: "Eğlence", symbol: "sparkles", colorToken: .mauve, sortOrder: 5),
        SpendingCategory(id: .fixed(7), name: "Giyim", symbol: "tshirt.fill", colorToken: .pinkLavender, sortOrder: 6),
        SpendingCategory(id: .fixed(8), name: "Diğer", symbol: "ellipsis.circle.fill", colorToken: .cognac, sortOrder: 7)
    ]
}

extension UUID {
    /// Deterministik kimlik: `UUID.fixed(3)` her zaman aynı değeri verir. Sadece varsayılan veriler için.
    public static func fixed(_ number: Int) -> UUID {
        let hex = String(format: "%012d", number)
        return UUID(uuidString: "00000000-0000-4000-8000-\(hex)") ?? UUID()
    }
}
