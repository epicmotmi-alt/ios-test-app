import Foundation
import SwiftUI

// MARK: - Stores

enum Store: String, Codable, CaseIterable, Identifiable, Sendable {
    case amazon
    case noon
    case shein
    case aliexpress
    case trendyol
    case temu
    case other

    var id: String { rawValue }

    /// The six priority stores shown in filters and fallback cards.
    static var priority: [Store] { [.amazon, .noon, .shein, .aliexpress, .trendyol, .temu] }

    var arabicName: String {
        switch self {
        case .amazon: return "أمازون"
        case .noon: return "نون"
        case .shein: return "شي إن"
        case .aliexpress: return "علي إكسبريس"
        case .trendyol: return "ترنديول"
        case .temu: return "تيمو"
        case .other: return "متجر آخر"
        }
    }

    var domain: String {
        switch self {
        case .amazon: return "amazon.sa"
        case .noon: return "noon.com"
        case .shein: return "ar.shein.com"
        case .aliexpress: return "aliexpress.com"
        case .trendyol: return "trendyol.com"
        case .temu: return "temu.com"
        case .other: return ""
        }
    }

    /// Stores with fast local Saudi delivery.
    var isLocal: Bool { self == .amazon || self == .noon }

    var brandColor: Color {
        switch self {
        case .amazon: return Color(red: 1.00, green: 0.60, blue: 0.00)
        case .noon: return Color(red: 0.93, green: 0.72, blue: 0.00)
        case .shein: return Color(red: 0.10, green: 0.10, blue: 0.12)
        case .aliexpress: return Color(red: 0.90, green: 0.24, blue: 0.18)
        case .trendyol: return Color(red: 0.96, green: 0.42, blue: 0.10)
        case .temu: return Color(red: 0.98, green: 0.45, blue: 0.09)
        case .other: return .gray
        }
    }

    /// Maps a result link/source string to a known store.
    static func detect(link: String, source: String) -> Store {
        let haystack = (link + " " + source).lowercased()
        if haystack.contains("amazon") { return .amazon }
        if haystack.contains("noon") { return .noon }
        if haystack.contains("shein") { return .shein }
        if haystack.contains("aliexpress") { return .aliexpress }
        if haystack.contains("trendyol") { return .trendyol }
        if haystack.contains("temu") { return .temu }
        return .other
    }
}

// MARK: - Search results

struct DetectedProduct: Codable, Equatable, Sendable {
    var nameEN: String
    var nameAR: String
    var brand: String
    var model: String
    var category: String
    var attributes: [String]
    var confidence: Double

    var displayTitle: String {
        if !nameAR.isEmpty { return nameAR }
        return nameEN
    }

    /// Query sent to shopping search engines.
    var searchQuery: String {
        var parts = [brand, model, nameEN].filter { !$0.isEmpty }
        if parts.isEmpty { parts = [nameAR] }
        return parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    static func placeholder(query: String) -> DetectedProduct {
        DetectedProduct(nameEN: query, nameAR: query, brand: "", model: "",
                        category: "", attributes: [], confidence: 0)
    }
}

struct ProductListing: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var store: Store
    var priceSAR: Double?
    var link: String
    var thumbnailURL: String?
    var rating: Double?
    var reviewCount: Int?
    /// 0...1 token-overlap relevance against the search query.
    var matchScore: Double

    init(id: UUID = UUID(), title: String, store: Store, priceSAR: Double?,
         link: String, thumbnailURL: String? = nil, rating: Double? = nil,
         reviewCount: Int? = nil, matchScore: Double = 0) {
        self.id = id
        self.title = title
        self.store = store
        self.priceSAR = priceSAR
        self.link = link
        self.thumbnailURL = thumbnailURL
        self.rating = rating
        self.reviewCount = reviewCount
        self.matchScore = matchScore
    }
}

struct SearchOutcome: Equatable, Sendable {
    var detected: DetectedProduct
    var listings: [ProductListing]
    var query: String
    var isDemo: Bool
    var isBarcode: Bool

    var pricedListings: [ProductListing] { listings.filter { $0.priceSAR != nil } }

    var cheapest: ProductListing? {
        pricedListings.min { ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity) }
    }

    var mostExpensive: ProductListing? {
        pricedListings.max { ($0.priceSAR ?? 0) < ($1.priceSAR ?? 0) }
    }

    /// Savings of the cheapest listing versus the most expensive one.
    var savings: Double? {
        guard let low = cheapest?.priceSAR, let high = mostExpensive?.priceSAR,
              high > low else { return nil }
        return high - low
    }

    /// Priority stores that returned no priced listing (need fallback cards).
    var missingStores: [Store] {
        let covered = Set(pricedListings.map { $0.store })
        return Store.priority.filter { !covered.contains($0) }
    }
}

enum SortOption: String, CaseIterable, Identifiable {
    case lowestPrice = "الأقل سعراً"
    case bestMatch = "الأكثر تطابقاً"
    case localFast = "توصيل محلي سريع"
    var id: String { rawValue }
}

// MARK: - Saved products

struct SavedProduct: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var query: String
    var lowestPriceSAR: Double?
    var storeRaw: String
    var link: String
    var thumbnailURL: String?
    var savedAt: Date

    var store: Store { Store(rawValue: storeRaw) ?? .other }
}

final class SavedStore: ObservableObject {
    @Published private(set) var items: [SavedProduct] = []
    private let key = "laqta.savedProducts.v1"

    init() { load() }

    func contains(query: String) -> Bool {
        items.contains { $0.query.lowercased() == query.lowercased() }
    }

    func add(_ item: SavedProduct) {
        items.removeAll { $0.query.lowercased() == item.query.lowercased() }
        items.insert(item, at: 0)
        persist()
    }

    func remove(_ item: SavedProduct) {
        items.removeAll { $0.id == item.id }
        persist()
    }

    func updatePrice(id: UUID, price: Double?, store: Store, link: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].lowestPriceSAR = price
        items[index].storeRaw = store.rawValue
        if !link.isEmpty { items[index].link = link }
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SavedProduct].self, from: data)
        else { return }
        items = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Scan history

struct HistoryEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var query: String
    var lowestPriceSAR: Double?
    var storeRaw: String?
    var date: Date
    /// Small JPEG thumbnail of the scanned photo, if any.
    var thumbnailData: Data?

    var store: Store? {
        guard let storeRaw else { return nil }
        return Store(rawValue: storeRaw)
    }
}

final class HistoryStore: ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []
    private let key = "laqta.scanHistory.v1"
    private let cap = 30

    init() { load() }

    func add(_ entry: HistoryEntry) {
        entries.removeAll { $0.query.lowercased() == entry.query.lowercased() }
        entries.insert(entry, at: 0)
        if entries.count > cap { entries = Array(entries.prefix(cap)) }
        persist()
    }

    func remove(_ entry: HistoryEntry) {
        entries.removeAll { $0.id == entry.id }
        persist()
    }

    func clearAll() {
        entries = []
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data)
        else { return }
        entries = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Settings

enum VisionProvider: String, CaseIterable, Identifiable, Sendable {
    case gemini = "Gemini"
    case openAI = "OpenAI"
    var id: String { rawValue }
    var defaultModel: String { self == .gemini ? "gemini-2.5-flash" : "gpt-4o-mini" }
}

enum SearchProvider: String, CaseIterable, Identifiable, Sendable {
    case serpApi = "SerpApi"
    case serper = "Serper"
    var id: String { rawValue }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system = "حسب النظام"
    case dark = "داكن"
    case light = "فاتح"
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

/// Immutable snapshot of settings + keys passed into async services.
struct SearchConfig: Sendable {
    var demoMode: Bool
    var visionProvider: VisionProvider
    var visionModel: String
    var visionKey: String
    var searchProvider: SearchProvider
    var searchKey: String
}

final class SettingsStore: ObservableObject {
    @Published var demoMode: Bool { didSet { defaults.set(demoMode, forKey: "laqta.demoMode") } }
    @Published var visionProvider: VisionProvider {
        didSet { defaults.set(visionProvider.rawValue, forKey: "laqta.visionProvider") }
    }
    @Published var searchProvider: SearchProvider {
        didSet { defaults.set(searchProvider.rawValue, forKey: "laqta.searchProvider") }
    }
    @Published var visionModel: String { didSet { defaults.set(visionModel, forKey: "laqta.visionModel") } }
    @Published var appearance: AppearanceMode {
        didSet { defaults.set(appearance.rawValue, forKey: "laqta.appearance") }
    }

    private let defaults = UserDefaults.standard

    init() {
        // Demo mode defaults ON so the app works immediately with no keys.
        if defaults.object(forKey: "laqta.demoMode") == nil {
            demoMode = true
        } else {
            demoMode = defaults.bool(forKey: "laqta.demoMode")
        }
        visionProvider = VisionProvider(rawValue: defaults.string(forKey: "laqta.visionProvider") ?? "") ?? .gemini
        searchProvider = SearchProvider(rawValue: defaults.string(forKey: "laqta.searchProvider") ?? "") ?? .serpApi
        visionModel = defaults.string(forKey: "laqta.visionModel") ?? ""
        appearance = AppearanceMode(rawValue: defaults.string(forKey: "laqta.appearance") ?? "") ?? .system
    }

    var effectiveVisionModel: String {
        let trimmed = visionModel.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? visionProvider.defaultModel : trimmed
    }

    func makeConfig() -> SearchConfig {
        SearchConfig(
            demoMode: demoMode,
            visionProvider: visionProvider,
            visionModel: effectiveVisionModel,
            visionKey: Keychain.load(account: Keychain.visionKeyAccount) ?? "",
            searchProvider: searchProvider,
            searchKey: Keychain.load(account: Keychain.searchKeyAccount) ?? ""
        )
    }
}
