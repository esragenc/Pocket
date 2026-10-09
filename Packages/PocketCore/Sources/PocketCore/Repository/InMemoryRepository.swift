import Foundation

/// Bellekte çalışan depo: testler ve SwiftUI önizlemeleri için. Diske hiçbir şey yazmaz.
///
/// NOT: `actor`, Swift'in veri yarışına karşı koruma sağlayan tipi. İçindeki değişkenlere aynı anda
/// tek bir çağrı erişir; dışarıdan her erişim `await` ister. JavaScript tek iş parçacıklı olduğu için
/// bu sorun yoktu; Swift'te arka plan görevleri gerçek paralel çalışır, actor bunu güvenli kılar.
public actor InMemoryRepository: PocketRepository {
    private var profile: Profile?
    private var categories: [SpendingCategory]
    private var templates: [QuickTemplate]
    private var months: [String: MonthData]

    public init(profile: Profile? = nil, categories: [SpendingCategory] = SpendingCategory.defaults, templates: [QuickTemplate] = [], months: [MonthData] = []) {
        self.profile = profile
        self.categories = categories
        self.templates = templates
        self.months = Dictionary(uniqueKeysWithValues: months.map { ($0.cycleID, $0) })
    }

    public func loadProfile() async throws -> Profile? { profile }
    public func save(profile: Profile) async throws { self.profile = profile }

    public func loadCategories() async throws -> [SpendingCategory] { categories }
    public func save(categories: [SpendingCategory]) async throws { self.categories = categories }

    public func loadTemplates() async throws -> [QuickTemplate] { templates }
    public func save(templates: [QuickTemplate]) async throws { self.templates = templates }

    public func loadMonth(cycleID: String) async throws -> MonthData? { months[cycleID] }
    public func save(month: MonthData) async throws { months[month.cycleID] = month }
    public func availableCycleIDs() async throws -> [String] { months.keys.sorted(by: >) }

    public func eraseAll() async throws {
        profile = nil
        categories = SpendingCategory.defaults
        templates = []
        months = [:]
    }
}
