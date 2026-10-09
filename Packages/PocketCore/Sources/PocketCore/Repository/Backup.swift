import Foundation

/// Tüm verinin tek dosyalık kopyası: iCloud Drive'a kaydetmek, cihaz değiştirmek ya da ileride
/// uzak depoya taşımak için. Depo bağımsız: hangi repository olursa olsun aynı biçim.
public struct BackupBundle: Codable, Sendable {
    public var formatVersion: Int
    public var exportedAt: Date
    public var profile: Profile?
    public var categories: [SpendingCategory]
    public var templates: [QuickTemplate]
    public var months: [MonthData]

    public init(formatVersion: Int = 1, exportedAt: Date = .now, profile: Profile?, categories: [SpendingCategory], templates: [QuickTemplate], months: [MonthData]) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.profile = profile
        self.categories = categories
        self.templates = templates
        self.months = months
    }
}

public enum BackupService {
    /// Depodaki her şeyi okuyup tek pakete toplar.
    public static func export(from repository: any PocketRepository) async throws -> BackupBundle {
        var months: [MonthData] = []
        for id in try await repository.availableCycleIDs() {
            if let month = try await repository.loadMonth(cycleID: id) { months.append(month) }
        }
        return BackupBundle(
            profile: try await repository.loadProfile(),
            categories: try await repository.loadCategories(),
            templates: try await repository.loadTemplates(),
            months: months
        )
    }

    /// Paketi depoya yazar; var olan veri silinir. Çağıran taraf kullanıcıdan onay almalı.
    public static func restore(_ bundle: BackupBundle, into repository: any PocketRepository) async throws {
        try await repository.eraseAll()
        if let profile = bundle.profile { try await repository.save(profile: profile) }
        try await repository.save(categories: bundle.categories)
        try await repository.save(templates: bundle.templates)
        for month in bundle.months { try await repository.save(month: month) }
    }

    public static func encode(_ bundle: BackupBundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(bundle)
    }

    public static func decode(_ data: Data) throws -> BackupBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupBundle.self, from: data)
    }
}

/// Harcamaları tabloya döker: Numbers, Excel, Google Sheets açar.
public enum CSVExporter {
    /// Sütunlar: tarih, ay, kategori, not, fiş tutarı, bütçeye düşen pay, kim ödedi.
    public static func expenses(_ months: [MonthData], categories: [SpendingCategory], locale: Locale = Locale(identifier: "tr_TR")) -> String {
        let formatter = ISO8601DateFormatter()
        var rows = ["tarih;ay;kategori;not;fis_tutari;benim_payim;odeyen"]
        let sorted = months.flatMap { month in month.expenses.map { (month.cycleID, $0) } }.sorted { $0.1.date < $1.1.date }
        for (cycleID, expense) in sorted {
            let category = categories.first { $0.id == expense.categoryID }?.name ?? "Diğer"
            rows.append([
                formatter.string(from: expense.date),
                cycleID,
                escape(category),
                escape(expense.note ?? ""),
                expense.amount.decimalValue.formatted(.number.locale(locale).grouping(.never)),
                expense.budgetAmount(in: categories).decimalValue.formatted(.number.locale(locale).grouping(.never)),
                expense.paidBy == .me ? "ben" : "o"
            ].joined(separator: ";"))
        }
        return rows.joined(separator: "\n")
    }

    // NOT: CSV'de alan içinde ; ya da tırnak varsa alan tırnaklanır, tırnak ikilenir. Noktalı virgül
    // ayırıcı, çünkü Türkçe Excel ondalıkta virgül kullanır ve virgül ayırıcıyı bozar.
    private static func escape(_ value: String) -> String {
        guard value.contains(";") || value.contains("\"") || value.contains("\n") else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
