import AppIntents
import Foundation
import PocketCore

// NOT: App Intents, uygulamanın "yapabildiklerini" sisteme tanıtır: widget butonları, Siri, Kısayollar,
// Control Center hepsi aynı intent'i çağırır. `perform()` içinde iş yapılır ve sonuç döner.
// Bu dosya hem uygulamada hem widget uzantısında derlenir; depoya doğrudan dosyadan erişir.

/// Widget'taki hızlı şablon butonu: tek dokunuşla harcama ekler, uygulamayı açmaz.
struct AddQuickTemplateIntent: AppIntent {
    static let title: LocalizedStringResource = "Hızlı harcama ekle"
    static let description = IntentDescription("Kayıtlı bir hızlı şablonu harcama olarak ekler.")

    @Parameter(title: "Şablon")
    var templateID: String

    init() {}

    init(templateID: UUID) {
        self.templateID = templateID.uuidString
    }

    func perform() async throws -> some IntentResult {
        let repository = SharedStorage.makeRepository()
        guard let id = UUID(uuidString: templateID),
              let template = try await repository.loadTemplates().first(where: { $0.id == id }),
              let profile = try await repository.loadProfile()
        else { return .result() }
        try await ExpenseWriter.append(
            Expense(amount: template.amount, categoryID: template.categoryID, note: template.title),
            profile: profile,
            repository: repository
        )
        SharedStorage.reloadWidgets()
        return .result()
    }
}

/// Siri / Kısayollar: "Pocket'a harcama ekle" → tutar ve kategori sorar.
struct LogExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Harcama ekle"
    static let description = IntentDescription("Pocket'a tutar ve kategoriyle harcama ekler.")

    @Parameter(title: "Tutar", requestValueDialog: "Ne kadar?")
    var amount: Double

    @Parameter(title: "Kategori", requestValueDialog: "Hangi kategori?")
    var category: CategoryEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$amount) lira \(\.$category) ekle")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let repository = SharedStorage.makeRepository()
        guard let profile = try await repository.loadProfile() else {
            return .result(dialog: "Önce Pocket'ı açıp kurulumu tamamla.")
        }
        let money = Money(decimal: Decimal(amount))
        try await ExpenseWriter.append(Expense(amount: money, categoryID: category.id), profile: profile, repository: repository)
        SharedStorage.reloadWidgets()
        return .result(dialog: "\(money.formatted(currencyCode: profile.currencyCode)) \(category.name) eklendi.")
    }
}

/// Siri'nin tanıdığı kategori. `AppEntity`, modeli sistem arayüzlerine açar.
struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Kategori")
    static let defaultQuery = CategoryQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct CategoryQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [CategoryEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CategoryEntity] {
        let categories = try await SharedStorage.makeRepository().loadCategories()
        return categories.sorted { $0.sortOrder < $1.sortOrder }.map { CategoryEntity(id: $0.id, name: $0.name) }
    }
}

/// Uygulama kapalıyken de harcama yazabilen küçük yardımcı: doğru ay dosyasını bulur, ekler, kaydeder.
enum ExpenseWriter {
    static func append(_ expense: Expense, profile: Profile, repository: LocalJSONRepository, calendar: Calendar = .current) async throws {
        let cycle = SalaryCycle(salaryDay: profile.salaryDay, calendar: calendar).cycle(containing: expense.date)
        var month = try await repository.loadMonth(cycleID: cycle.id) ?? MonthData(cycleID: cycle.id)
        month.expenses.append(expense)
        try await repository.save(month: month)
    }
}

/// Siri'ye öğretilen cümleler. Uygulama yüklenince otomatik kaydolur.
struct PocketShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogExpenseIntent(),
            phrases: [
                "\(.applicationName) harcama ekle",
                "\(.applicationName) ile harcama ekle",
                "Log an expense in \(.applicationName)"
            ],
            shortTitle: "Harcama ekle",
            systemImageName: "minus.circle.fill"
        )
    }
}

/// Deep link biçimi: `pocket://add?category=<uuid>&amount=<kuruş>`.
enum DeepLink {
    static let scheme = "pocket"

    static func addExpense(categoryID: UUID? = nil) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "add"
        if let categoryID { components.queryItems = [URLQueryItem(name: "category", value: categoryID.uuidString)] }
        return components.url ?? URL(string: "pocket://add")!
    }

    static func parse(_ url: URL) -> (categoryID: UUID?, amount: Money?)? {
        guard url.scheme == scheme, url.host == "add" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let category = items.first { $0.name == "category" }?.value.flatMap(UUID.init(uuidString:))
        let amount = items.first { $0.name == "amount" }?.value.flatMap(Int.init).map { Money(kurus: $0) }
        return (category, amount)
    }
}

/// Uygulamayı harcama ekleme ekranında açan intent. `openAppWhenRun` ile uygulama öne gelir;
/// uygulama tarafı `LaunchRequest.pendingAdd` bayrağını okuyup sheet'i açar.
struct OpenAddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Harcama ekle"
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        LaunchRequest.requestAdd()
        return .result()
    }
}

/// Uygulamaya "açılınca numpad'i aç" demenin basit yolu: App Group'taki UserDefaults'a bayrak.
enum LaunchRequest {
    private static let key = "pendingAddExpense"
    private static var defaults: UserDefaults { UserDefaults(suiteName: SharedStorage.appGroupID) ?? .standard }

    static func requestAdd() { defaults.set(true, forKey: key) }

    static func consumeAdd() -> Bool {
        let pending = defaults.bool(forKey: key)
        if pending { defaults.set(false, forKey: key) }
        return pending
    }
}
