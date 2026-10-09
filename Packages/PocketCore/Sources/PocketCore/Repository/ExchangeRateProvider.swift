import Foundation

/// Kur kaynağı. Test ve önizleme sahte sürüm kullanır, uygulama internetten çeker.
///
/// NOT: Protokol sayesinde kaynağı değiştirmek (başka API, önbellek) tek sınıf işi. Uygulamanın tek
/// internet erişimi budur; kendi sunucumuz yok, sadece herkese açık bir kur servisinden okunur.
public protocol ExchangeRateProvider: Sendable {
    /// `base` cinsinden 1 birimin `symbols` karşılıkları: ["TRY": 55.2, "EUR": 1.17].
    func rates(base: String, symbols: [String]) async throws -> [String: Decimal]
}

/// Frankfurter: Avrupa Merkez Bankası'nın günlük kurları, ücretsiz ve anahtarsız.
/// Örnek: https://api.frankfurter.app/latest?from=GBP&to=TRY,EUR,USD
public struct FrankfurterRateProvider: ExchangeRateProvider {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func rates(base: String, symbols: [String]) async throws -> [String: Decimal] {
        let targets = symbols.filter { $0 != base }
        guard !targets.isEmpty else { return [:] }
        var components = URLComponents(string: "https://api.frankfurter.app/latest")
        components?.queryItems = [URLQueryItem(name: "from", value: base), URLQueryItem(name: "to", value: targets.joined(separator: ","))]
        guard let url = components?.url else { throw RateError.badRequest }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { throw RateError.badResponse }
        return try Self.parse(data)
    }

    /// JSON: {"amount":1.0,"base":"GBP","date":"2026-10-09","rates":{"TRY":55.21,"EUR":1.17}}
    static func parse(_ data: Data) throws -> [String: Decimal] {
        struct Payload: Decodable { var rates: [String: Double] }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        // NOT: Double → Decimal çevirimi string üzerinden yapılır ki 55.21 tam olarak 55.21 kalsın.
        return payload.rates.reduce(into: [:]) { result, pair in
            if let decimal = Decimal(string: String(pair.value)) { result[pair.key] = decimal }
        }
    }

    public enum RateError: Error { case badRequest, badResponse }
}

/// Sabit kur döndüren sahte kaynak; önizleme ve testler için.
public struct StaticRateProvider: ExchangeRateProvider {
    public var table: [String: Decimal]
    public init(_ table: [String: Decimal]) { self.table = table }
    public func rates(base: String, symbols: [String]) async throws -> [String: Decimal] {
        table.filter { symbols.contains($0.key) }
    }
}
