import Foundation

/// Zarfa ne kadar pay ayrılacağı: harcanabilirin yüzdesi ya da sabit tutar.
public enum Allocation: Hashable, Codable, Sendable {
    case percent(Int)
    case amount(Money)
}

/// Zarf (hedef gider grubu): "Temel ihtiyaçlar %50" gibi. Kategoriler zarflara bağlanır,
/// harcama kategorisi üzerinden zarfına düşer. `isSavings` zarfı harcanmaz, kenara ayrılır.
public struct Envelope: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var colorToken: CategoryColorToken
    public var allocation: Allocation
    public var categoryIDs: [SpendingCategory.ID]
    public var isSavings: Bool
    public var sortOrder: Int

    public init(id: UUID = UUID(), name: String, symbol: String, colorToken: CategoryColorToken, allocation: Allocation, categoryIDs: [SpendingCategory.ID] = [], isSavings: Bool = false, sortOrder: Int) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.colorToken = colorToken
        self.allocation = allocation
        self.categoryIDs = categoryIDs
        self.isSavings = isSavings
        self.sortOrder = sortOrder
    }
}

extension Envelope {
    /// Varsayılan şablon: Temel / Keyif / Birikim. Kullanıcı Profil'den değiştirir.
    public static let defaultTemplate: [Envelope] = [
        Envelope(id: .fixed(101), name: "Temel ihtiyaçlar", symbol: "house.fill", colorToken: .pond, allocation: .percent(55),
                 categoryIDs: [.fixed(1), .fixed(4), .fixed(5), .fixed(8)], sortOrder: 0),
        Envelope(id: .fixed(102), name: "Keyif", symbol: "sparkles", colorToken: .blossom, allocation: .percent(30),
                 categoryIDs: [.fixed(2), .fixed(3), .fixed(6), .fixed(7)], sortOrder: 1),
        Envelope(id: .fixed(103), name: "Birikim", symbol: "leaf.fill", colorToken: .sage, allocation: .percent(15),
                 isSavings: true, sortOrder: 2)
    ]
}

/// Bu aya özel planlı ek harcama: tatil, hediye, doktor. Harcanabilirden peşin düşer.
public struct PlannedExtra: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var amount: Money

    public init(id: UUID = UUID(), name: String, amount: Money) {
        self.id = id
        self.name = name
        self.amount = amount
    }
}

/// Bir döngünün planı: zarflar, ek harcamalar, onaylandı mı. Ay dosyasında saklanır.
public struct SpendingPlan: Hashable, Codable, Sendable {
    public var envelopes: [Envelope]
    public var extras: [PlannedExtra]
    /// Maaş günü ritüeli tamamlandı mı. Değilse ana ekran planı onaylamayı önerir, yine de şablonla çalışır.
    public var isConfirmed: Bool

    public init(envelopes: [Envelope], extras: [PlannedExtra] = [], isConfirmed: Bool = false) {
        self.envelopes = envelopes
        self.extras = extras
        self.isConfirmed = isConfirmed
    }

    public var extrasTotal: Money { extras.map(\.amount).sum() }
}
