import Foundation

/// Veriyi telefonda JSON dosyaları olarak tutan depo.
///
/// Dosya düzeni:
/// ```
/// <root>/profile.json
/// <root>/categories.json
/// <root>/templates.json
/// <root>/months/2026-10.json
/// ```
/// `root` App Group container'ı (widget ile paylaşım) ya da uygulamanın kendi Application Support klasörü.
public actor LocalJSONRepository: PocketRepository {
    private let root: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(root: URL, fileManager: FileManager = .default) {
        self.root = root
        self.fileManager = fileManager
        // NOT: Tarihler ISO 8601 string olarak yazılır ("2026-10-09T08:30:00Z"); Apple'ın varsayılanı
        // 2001'den itibaren saniye sayısıdır ve başka platformda anlamsızdır.
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    // MARK: - PocketRepository

    public func loadProfile() async throws -> Profile? {
        try read(Profile.self, at: profileURL)
    }

    public func save(profile: Profile) async throws {
        try write(profile, to: profileURL)
    }

    public func loadCategories() async throws -> [SpendingCategory] {
        try read([SpendingCategory].self, at: categoriesURL) ?? SpendingCategory.defaults
    }

    public func save(categories: [SpendingCategory]) async throws {
        try write(categories, to: categoriesURL)
    }

    public func loadTemplates() async throws -> [QuickTemplate] {
        try read([QuickTemplate].self, at: templatesURL) ?? []
    }

    public func save(templates: [QuickTemplate]) async throws {
        try write(templates, to: templatesURL)
    }

    public func loadMonth(cycleID: String) async throws -> MonthData? {
        try read(MonthData.self, at: monthURL(cycleID))
    }

    public func save(month: MonthData) async throws {
        try write(month, to: monthURL(month.cycleID))
    }

    public func availableCycleIDs() async throws -> [String] {
        guard fileManager.fileExists(atPath: monthsDirectory.path) else { return [] }
        let files = try fileManager.contentsOfDirectory(atPath: monthsDirectory.path)
        return files
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
            .sorted(by: >)
    }

    public func eraseAll() async throws {
        guard fileManager.fileExists(atPath: root.path) else { return }
        try fileManager.removeItem(at: root)
    }

    // MARK: - Paths

    private var profileURL: URL { root.appendingPathComponent("profile.json") }
    private var categoriesURL: URL { root.appendingPathComponent("categories.json") }
    private var templatesURL: URL { root.appendingPathComponent("templates.json") }
    private var monthsDirectory: URL { root.appendingPathComponent("months", isDirectory: true) }
    private func monthURL(_ cycleID: String) -> URL { monthsDirectory.appendingPathComponent("\(cycleID).json") }

    // MARK: - Generic read / write

    // NOT: `<T: Decodable>` generic fonksiyon: TypeScript'teki `<T>` ile aynı fikir, ama Swift
    // T'nin `Decodable` olmasını derleme zamanında şart koşar. Tek bir okuma fonksiyonu tüm modellere yeter.
    private func read<T: Decodable>(_ type: T.Type, at url: URL) throws -> T? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(T.self, from: data)
        } catch let error as DecodingError {
            throw RepositoryError.corruptFile("\(url.lastPathComponent): \(error)")
        } catch {
            throw RepositoryError.ioFailure("\(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    /// Atomik yazma: önce geçici dosyaya, sonra yerine koy. Yarıda kesilen yazma eski dosyayı bozmaz.
    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        do {
            let directory = url.deletingLastPathComponent()
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(value)
            try data.write(to: url, options: .atomic)
        } catch {
            throw RepositoryError.ioFailure("\(url.lastPathComponent): \(error.localizedDescription)")
        }
    }
}

extension LocalJSONRepository {
    /// Uygulamanın kullanacağı kök klasör. App Group varsa onu, yoksa Application Support'u seçer.
    ///
    /// NOT: `containerURL(...)` bir `URL?` döndürür (optional). `??` ile "yoksa şunu kullan" deriz;
    /// TypeScript'teki `??` ile aynı, ama Swift optional'ı açmadan değeri kullanmana izin vermez.
    public static func defaultRoot(appGroupID: String?, fileManager: FileManager = .default) -> URL {
        if let appGroupID, let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return container.appendingPathComponent("PocketData", isDirectory: true)
        }
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return support.appendingPathComponent("PocketData", isDirectory: true)
    }
}
