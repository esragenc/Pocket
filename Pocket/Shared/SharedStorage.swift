import Foundation
import PocketCore
import WidgetKit

/// Uygulama ile widget'ın ortak kullandığı depo ayarları. Her iki hedefte de derlenir.
///
/// NOT: App Group, iki ayrı sürecin (uygulama ve widget uzantısı) aynı klasörü görmesini sağlar.
/// Kimlik `group.` ile başlar ve her iki hedefin entitlements dosyasında yer alır.
enum SharedStorage {
    static let appGroupID = "group.com.whatsinmypocket.pocket"

    static var root: URL {
        LocalJSONRepository.defaultRoot(appGroupID: appGroupID)
    }

    static func makeRepository() -> LocalJSONRepository {
        LocalJSONRepository(root: root)
    }

    /// Veri değişince widget'lara "yeniden çiz" der. Uygulama her kayıttan sonra çağırır.
    static func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Eski sürüm veriyi Application Support'ta tutuyordu; ilk açılışta App Group'a taşınır.
    static func migrateLegacyDataIfNeeded(fileManager: FileManager = .default) {
        let legacy = LocalJSONRepository.defaultRoot(appGroupID: nil, fileManager: fileManager)
        let target = root
        guard legacy != target,
              fileManager.fileExists(atPath: legacy.path),
              !fileManager.fileExists(atPath: target.appendingPathComponent("profile.json").path)
        else { return }
        try? fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fileManager.removeItem(at: target)
        try? fileManager.moveItem(at: legacy, to: target)
    }
}

/// Widget'ın gösterdiği özet: bugün kalan, ay durumu, hızlı şablonlar. Uygulamanın durumundan bağımsız,
/// doğrudan dosyadan hesaplanır; böylece widget uygulama kapalıyken de doğru sayıyı gösterir.
struct WidgetSnapshot: Sendable {
    struct Template: Identifiable, Sendable {
        var id: UUID
        var title: String
        var amount: Money
        var symbol: String
        var colorToken: CategoryColorToken
    }

    var todayAllowance: Money
    var spentFraction: Double
    var daysRemaining: Int
    var isRedMode: Bool
    var shortfall: Money
    var currencyCode: String
    var templates: [Template]
    var isOnboarded: Bool

    static let placeholder = WidgetSnapshot(
        todayAllowance: Money(lira: 430), spentFraction: 0.62, daysRemaining: 12, isRedMode: false, shortfall: .zero, currencyCode: "TRY",
        templates: [
            Template(id: UUID(), title: "Kahve", amount: Money(lira: 80), symbol: "cup.and.saucer.fill", colorToken: .caramel),
            Template(id: UUID(), title: "Metro", amount: Money(lira: 20), symbol: "tram.fill", colorToken: .pastelBlue)
        ],
        isOnboarded: true
    )

    static func load(calendar: Calendar = .current) async -> WidgetSnapshot {
        let repository = SharedStorage.makeRepository()
        guard let profile = try? await repository.loadProfile() else {
            return WidgetSnapshot(todayAllowance: .zero, spentFraction: 0, daysRemaining: 0, isRedMode: false, shortfall: .zero, currencyCode: "TRY", templates: [], isOnboarded: false)
        }
        let categories = (try? await repository.loadCategories()) ?? SpendingCategory.defaults
        let templates = (try? await repository.loadTemplates()) ?? []
        let cycle = SalaryCycle(salaryDay: profile.salaryDay, calendar: calendar).cycle(containing: .now)
        let month = (try? await repository.loadMonth(cycleID: cycle.id)) ?? MonthData(cycleID: cycle.id)
        let plan = month.plan ?? SpendingPlan(envelopes: profile.envelopeTemplate)
        let summary = BudgetEngine.summary(profile: profile.active(in: cycle.id), plan: plan, expenses: month.expenses, categories: categories, cycle: cycle, today: .now, calendar: calendar)
        return WidgetSnapshot(
            todayAllowance: summary.todayAllowance.roundedToLira,
            spentFraction: summary.spentFraction,
            daysRemaining: summary.daysRemaining,
            isRedMode: summary.available.isNegative,
            shortfall: Money(kurus: max(-summary.available.kurus, 0)),
            currencyCode: profile.currencyCode,
            templates: templates.sorted { $0.sortOrder < $1.sortOrder }.prefix(4).map { template in
                let category = categories.first { $0.id == template.categoryID }
                return Template(id: template.id, title: template.title, amount: template.amount, symbol: category?.symbol ?? "tag.fill", colorToken: category?.colorToken ?? .sage)
            },
            isOnboarded: true
        )
    }
}
