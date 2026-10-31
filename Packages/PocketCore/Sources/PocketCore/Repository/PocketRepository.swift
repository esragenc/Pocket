import Foundation

/// Bir döngünün tüm verisi: dosyada `months/2026-10.json` olarak saklanır.
public struct MonthData: Hashable, Codable, Sendable {
    public var schemaVersion: Int
    public var cycleID: String
    public var expenses: [Expense]
    /// Bu döngüde "ödendi" işaretlenen sabit giderler ve borç ödemeleri.
    public var paidFixedExpenseIDs: Set<FixedExpense.ID>
    /// Borç "ödendi" denince kalan borçtan ne düşüldü (anahtar: borç id). Geri alınınca aynı tutar geri eklenir;
    /// böylece asgari tutar küçülse de borç erimez.
    public var paidDebtDeltas: [String: Money]
    /// Takvimden "ödendi" denince oluşan ödeme kaydının kimliği (anahtar: borç id); geri alınca silinir.
    public var paidDebtPaymentIDs: [String: String]
    /// Döngü açılırken her borcun bakiyesi (anahtar: borç id); "ay başından beri ne kadar eridi" için.
    public var debtBalancesAtStart: [String: Money]
    /// Bu döngünün zarf planı. Yoksa profildeki şablon onaysız kullanılır.
    public var plan: SpendingPlan?
    /// Ortak bakiyeden "ödendi" ile kapatılan kısım; kalan bakiye = toplam etki − bu.
    public var settledBalance: Money
    /// Döngü açılırken toplam borç; raporda "borçta ne kadar yol alındı" için.
    public var debtAtStart: Money?
    /// Döngü kapanınca üretilen rapor; geçmiş aylar için saklanır.
    public var report: MonthlyReport?

    public init(schemaVersion: Int = 1, cycleID: String, expenses: [Expense] = [], paidFixedExpenseIDs: Set<FixedExpense.ID> = [], paidDebtDeltas: [String: Money] = [:], paidDebtPaymentIDs: [String: String] = [:], debtBalancesAtStart: [String: Money] = [:], plan: SpendingPlan? = nil, settledBalance: Money = .zero, debtAtStart: Money? = nil, report: MonthlyReport? = nil) {
        self.schemaVersion = schemaVersion
        self.cycleID = cycleID
        self.expenses = expenses
        self.paidFixedExpenseIDs = paidFixedExpenseIDs
        self.paidDebtDeltas = paidDebtDeltas
        self.paidDebtPaymentIDs = paidDebtPaymentIDs
        self.debtBalancesAtStart = debtBalancesAtStart
        self.plan = plan
        self.settledBalance = settledBalance
        self.debtAtStart = debtAtStart
        self.report = report
    }

    /// Ay ortasında eklenen borcun başlangıç bakiyesi; "ay başı" ve "ay başından beri" bu borç için de anlamlı olsun.
    ///
    /// NOT: Önceden başlangıç bakiyeleri yalnızca döngü açılırken yazılıyordu. Sonradan eklenen borç için
    /// "Ay başı" o anki bakiye (ödeme sonrası 0 bile) görünüyor, toplam "değişmedi" diyordu.
    public mutating func registerNewDebt(_ debt: Debt, converter: CurrencyConverter) {
        let key = debt.id.uuidString
        guard debtBalancesAtStart[key] == nil else { return }
        debtBalancesAtStart[key] = debt.remaining
        debtAtStart = (debtAtStart ?? .zero) + converter.toBase(debt.remaining, from: debt.currencyCode)
    }

    /// Silinen borcun payı başlangıç toplamından düşer; yoksa "ay başından beri −25.000" gibi hayalet azalma görünür.
    public mutating func unregisterDebt(_ debt: Debt, converter: CurrencyConverter) {
        let key = debt.id.uuidString
        guard let start = debtBalancesAtStart.removeValue(forKey: key) else { return }
        debtAtStart = max((debtAtStart ?? .zero) - converter.toBase(start, from: debt.currencyCode), .zero)
    }

    // NOT: Yeni alan eski dosyada yoksa `decodeIfPresent` ile boş kabul edilir; dosya formatı geriye uyumlu kalır.
    private enum CodingKeys: String, CodingKey { case schemaVersion, cycleID, expenses, paidFixedExpenseIDs, paidDebtDeltas, paidDebtPaymentIDs, debtBalancesAtStart, plan, settledBalance, debtAtStart, report }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            schemaVersion: try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1,
            cycleID: try container.decode(String.self, forKey: .cycleID),
            expenses: try container.decodeIfPresent([Expense].self, forKey: .expenses) ?? [],
            paidFixedExpenseIDs: try container.decodeIfPresent(Set<FixedExpense.ID>.self, forKey: .paidFixedExpenseIDs) ?? [],
            paidDebtDeltas: try container.decodeIfPresent([String: Money].self, forKey: .paidDebtDeltas) ?? [:],
            paidDebtPaymentIDs: try container.decodeIfPresent([String: String].self, forKey: .paidDebtPaymentIDs) ?? [:],
            debtBalancesAtStart: try container.decodeIfPresent([String: Money].self, forKey: .debtBalancesAtStart) ?? [:],
            plan: try container.decodeIfPresent(SpendingPlan.self, forKey: .plan),
            settledBalance: try container.decodeIfPresent(Money.self, forKey: .settledBalance) ?? .zero,
            debtAtStart: try container.decodeIfPresent(Money.self, forKey: .debtAtStart),
            report: try container.decodeIfPresent(MonthlyReport.self, forKey: .report)
        )
    }
}

/// Uygulamanın veriye tek giriş kapısı. Ekranlar ve AppState yalnızca bu protokolü bilir.
///
/// NOT: `protocol` TypeScript'teki `interface`. Fonksiyonlar `async throws`: uzak bir API çağrısı gibi
/// tasarlandı ki ileride CloudKit ya da Supabase'e geçince imza değişmesin. `throws` hata fırlatabilir
/// demek; çağıran `try await` yazar ve hatayı `do/catch` ile yakalar, Promise reject'in tip güvenli hali.
public protocol PocketRepository: Sendable {
    func loadProfile() async throws -> Profile?
    func save(profile: Profile) async throws

    func loadCategories() async throws -> [SpendingCategory]
    func save(categories: [SpendingCategory]) async throws

    func loadTemplates() async throws -> [QuickTemplate]
    func save(templates: [QuickTemplate]) async throws

    func loadMonth(cycleID: String) async throws -> MonthData?
    func save(month: MonthData) async throws
    /// Kayıtlı tüm döngü kimlikleri, yeniden eskiye. Geçmiş ekranı için.
    func availableCycleIDs() async throws -> [String]

    /// Her şeyi siler. Sadece Ayarlar > Sıfırla için.
    func eraseAll() async throws
}

public enum RepositoryError: Error, Equatable {
    case corruptFile(String)
    case ioFailure(String)
}
