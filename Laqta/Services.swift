import Foundation
import UIKit

// MARK: - Errors

enum LaqtaError: LocalizedError {
    case missingVisionKey
    case missingSearchKey
    case network(String)
    case badResponse(String)
    case visionFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingVisionKey:
            return "أضف مفتاح Vision API من الإعدادات، أو فعّل الوضع التجريبي لتجربة التطبيق فورًا."
        case .missingSearchKey:
            return "أضف مفتاح بحث الأسعار (SerpApi أو Serper) من الإعدادات، أو فعّل الوضع التجريبي."
        case .network(let message):
            return "تعذر الاتصال بالشبكة: \(message)"
        case .badResponse(let message):
            return "وصل رد غير متوقع من الخدمة: \(message)"
        case .visionFailed(let message):
            return "تعذر التعرف على المنتج من الصورة: \(message)"
        }
    }
}

// MARK: - Store deep links

enum DeepLinks {
    static func searchURL(store: Store, query: String) -> String {
        let encoded = encode(query)
        switch store {
        case .amazon: return "https://www.amazon.sa/s?k=\(encoded)"
        case .noon: return "https://www.noon.com/saudi-ar/search/?q=\(encoded)"
        case .shein: return "https://ar.shein.com/pdsearch/\(encoded)/"
        case .aliexpress: return "https://www.aliexpress.com/wholesale?SearchText=\(encoded)"
        case .trendyol: return "https://www.trendyol.com/sr?q=\(encoded)"
        case .temu: return "https://www.temu.com/search_result.html?search_key=\(encoded)"
        case .other: return "https://www.google.com/search?q=\(encoded)"
        }
    }

    static func encode(_ query: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
    }
}

// MARK: - Price parsing & currency

enum PriceParser {
    /// Extracts (amount, currencyCode) from a price string like "$129.99" or "٤٥٩ ر.س".
    static func parse(_ raw: String) -> (amount: Double, currency: String)? {
        let normalized = normalizeDigits(raw)
        let currency = detectCurrency(in: normalized)
        let cleaned = normalized
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "٬", with: "")
        guard let regex = try? NSRegularExpression(pattern: "[0-9]+(?:\\.[0-9]+)?"),
              let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
              let range = Range(match.range, in: cleaned),
              let amount = Double(cleaned[range]), amount > 0
        else { return nil }
        return (amount, currency)
    }

    static func detectCurrency(in text: String) -> String {
        let upper = text.uppercased()
        if upper.contains("SAR") || text.contains("ر.س") || text.contains("ريال") { return "SAR" }
        if upper.contains("AED") || text.contains("د.إ") { return "AED" }
        if upper.contains("KWD") || text.contains("د.ك") { return "KWD" }
        if upper.contains("QAR") || text.contains("ر.ق") { return "QAR" }
        if upper.contains("USD") || text.contains("$") { return "USD" }
        if upper.contains("EUR") || text.contains("€") { return "EUR" }
        if upper.contains("GBP") || text.contains("£") { return "GBP" }
        if upper.contains("TRY") || text.contains("₺") || upper.contains(" TL") { return "TRY" }
        if upper.contains("CNY") || upper.contains("RMB") || text.contains("¥") { return "CNY" }
        if upper.contains("INR") || text.contains("₹") { return "INR" }
        return "SAR"
    }

    private static func normalizeDigits(_ text: String) -> String {
        let arabic = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]
        var result = text
        for (index, digit) in arabic.enumerated() {
            result = result.replacingOccurrences(of: digit, with: "\(index)")
        }
        return result.replacingOccurrences(of: "٫", with: ".")
    }
}

enum CurrencyService {
    /// Hardcoded fallback: value of 1 unit in SAR.
    private static let fallbackToSAR: [String: Double] = [
        "SAR": 1, "USD": 3.75, "EUR": 4.05, "GBP": 4.75, "TRY": 0.11,
        "AED": 1.02, "KWD": 12.2, "QAR": 1.03, "CNY": 0.52, "INR": 0.045
    ]
    private static let cacheKey = "laqta.exchangeRates.v1"
    private static let cacheDateKey = "laqta.exchangeRates.date"

    static func convertToSAR(amount: Double, currency: String) async -> Double {
        if currency == "SAR" { return amount }
        if let rates = await liveRates(),
           let perUSD = rates[currency], perUSD > 0,
           let sarPerUSD = rates["SAR"], sarPerUSD > 0 {
            return amount / perUSD * sarPerUSD
        }
        return amount * (fallbackToSAR[currency] ?? 3.75)
    }

    /// Rates per 1 USD from open.er-api.com, cached for 24 hours.
    private static func liveRates() async -> [String: Double]? {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode([String: Double].self, from: data),
           let date = defaults.object(forKey: cacheDateKey) as? Date,
           Date().timeIntervalSince(date) < 24 * 3600 {
            return cached
        }
        guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawRates = json["rates"] as? [String: Any] else { return nil }
            var rates: [String: Double] = [:]
            for (code, value) in rawRates {
                if let number = value as? NSNumber { rates[code] = number.doubleValue }
            }
            guard !rates.isEmpty else { return nil }
            if let encoded = try? JSONEncoder().encode(rates) {
                defaults.set(encoded, forKey: cacheKey)
                defaults.set(Date(), forKey: cacheDateKey)
            }
            return rates
        } catch {
            // Fall back to a stale cache if we have one.
            if let data = defaults.data(forKey: cacheKey),
               let cached = try? JSONDecoder().decode([String: Double].self, from: data) {
                return cached
            }
            return nil
        }
    }
}

// MARK: - Networking helpers

enum HTTP {
    static func session() -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 40
        return URLSession(configuration: config)
    }

    static func jsonObject(from data: Data) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LaqtaError.badResponse("تنسيق JSON غير صالح")
        }
        return object
    }

    static func checkStatus(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if (200...299).contains(http.statusCode) { return }
        let body = String(data: data, encoding: .utf8) ?? ""
        let snippet = String(body.prefix(180))
        throw LaqtaError.badResponse("رمز \(http.statusCode) \(snippet)")
    }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        // Explicit 1x scale: the default renderer uses the screen scale
        // (3x), tripling bitmap size and memory for no benefit here.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// MARK: - Vision identification

enum VisionService {
    private static let prompt = """
    Identify the main product in this image for price comparison shopping in Saudi Arabia. \
    Reply with JSON only, no markdown, in exactly this shape: \
    {"name_en":"...","name_ar":"...","brand":"...","model":"...","category":"...","attributes":["...","..."],"confidence":0.0} \
    name_ar must be the product name in Arabic. confidence is your certainty from 0 to 1. \
    If unsure of brand or model, use empty strings.
    """

    static func identify(image: UIImage, config: SearchConfig) async throws -> DetectedProduct {
        guard !config.visionKey.isEmpty else { throw LaqtaError.missingVisionKey }
        let prepared = image.resized(maxDimension: 1024)
        guard let jpeg = prepared.jpegData(compressionQuality: 0.7) else {
            throw LaqtaError.visionFailed("تعذر تجهيز الصورة")
        }
        let text: String
        switch config.visionProvider {
        case .gemini:
            text = try await gemini(jpeg: jpeg, config: config)
        case .openAI:
            text = try await openAI(jpeg: jpeg, config: config)
        }
        return try parseDetected(from: text)
    }

    private static func gemini(jpeg: Data, config: SearchConfig) async throws -> String {
        let model = config.visionModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? config.visionModel
        let urlString = "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(config.visionKey)"
        guard let url = URL(string: urlString) else { throw LaqtaError.visionFailed("رابط غير صالح") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let textPart: [String: Any] = ["text": prompt]
        let imagePart: [String: Any] = [
            "inline_data": ["mime_type": "image/jpeg", "data": jpeg.base64EncodedString()]
        ]
        let content: [String: Any] = ["parts": [textPart, imagePart]]
        let generationConfig: [String: Any] = ["responseMimeType": "application/json", "temperature": 0.1]
        let body: [String: Any] = [
            "contents": [content],
            "generationConfig": generationConfig
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await perform(request)
        try HTTP.checkStatus(response, data: data)
        let json = try HTTP.jsonObject(from: data)
        guard let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.compactMap({ $0["text"] as? String }).first
        else { throw LaqtaError.visionFailed("رد فارغ من Gemini") }
        return text
    }

    private static func openAI(jpeg: Data, config: SearchConfig) async throws -> String {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw LaqtaError.visionFailed("رابط غير صالح")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.visionKey)", forHTTPHeaderField: "Authorization")
        let dataURI = "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
        let textPart: [String: Any] = ["type": "text", "text": prompt]
        let imagePart: [String: Any] = ["type": "image_url", "image_url": ["url": dataURI]]
        let message: [String: Any] = ["role": "user", "content": [textPart, imagePart]]
        let body: [String: Any] = [
            "model": config.visionModel,
            "temperature": 0.1,
            "response_format": ["type": "json_object"],
            "messages": [message]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await perform(request)
        try HTTP.checkStatus(response, data: data)
        let json = try HTTP.jsonObject(from: data)
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String
        else { throw LaqtaError.visionFailed("رد فارغ من OpenAI") }
        return text
    }

    private static func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await HTTP.session().data(for: request)
        } catch {
            throw LaqtaError.network(error.localizedDescription)
        }
    }

    static func parseDetected(from text: String) throws -> DetectedProduct {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            cleaned = cleaned
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Extract the outermost JSON object if the model added prose.
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw LaqtaError.visionFailed("تعذر قراءة نتيجة التعرف") }

        func string(_ keys: [String]) -> String {
            for key in keys {
                if let value = json[key] as? String, !value.isEmpty { return value }
            }
            return ""
        }
        let nameEN = string(["name_en", "nameEn", "name", "product_name"])
        let nameAR = string(["name_ar", "nameAr", "arabic_name"])
        guard !nameEN.isEmpty || !nameAR.isEmpty else {
            throw LaqtaError.visionFailed("لم يتم التعرف على منتج واضح في الصورة")
        }
        var confidence = 0.0
        if let number = json["confidence"] as? NSNumber { confidence = number.doubleValue }
        if confidence > 1 { confidence /= 100 }
        let attributes = (json["attributes"] as? [Any])?.compactMap { $0 as? String } ?? []
        return DetectedProduct(
            nameEN: nameEN,
            nameAR: nameAR,
            brand: string(["brand"]),
            model: string(["model", "model_number"]),
            category: string(["category"]),
            attributes: Array(attributes.prefix(5)),
            confidence: min(max(confidence, 0), 1)
        )
    }
}

// MARK: - Shopping search

enum ShoppingService {
    static func search(query: String, config: SearchConfig) async throws -> [ProductListing] {
        guard !config.searchKey.isEmpty else { throw LaqtaError.missingSearchKey }
        var queries = [query]
        for store in Store.priority {
            queries.append("site:\(store.domain) \(query)")
        }

        // A named struct (not a tuple) as the child result: tuple results
        // returned from do/catch arms are miscompiled at -O in Swift 6.3/6.4.
        struct SearchBatch: Sendable {
            let listings: [ProductListing]
            let errorMessage: String?
        }
        let results: [SearchBatch] = await withTaskGroup(
            of: SearchBatch.self
        ) { group in
            for singleQuery in queries {
                group.addTask {
                    do {
                        let listings = try await searchOnce(query: singleQuery, config: config, baseQuery: query)
                        return SearchBatch(listings: listings, errorMessage: nil)
                    } catch {
                        return SearchBatch(listings: [], errorMessage: error.localizedDescription)
                    }
                }
            }
            var collected: [SearchBatch] = []
            for await result in group { collected.append(result) }
            return collected
        }

        let all = deduplicated(results.flatMap { $0.listings })
        if all.isEmpty, let firstError = results.compactMap({ $0.errorMessage }).first {
            throw LaqtaError.badResponse(firstError)
        }
        return all.sorted { ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity) }
    }

    private static func deduplicated(_ listings: [ProductListing]) -> [ProductListing] {
        var seen = Set<String>()
        var unique: [ProductListing] = []
        for listing in listings {
            let key = listing.link.lowercased().isEmpty
                ? listing.title.lowercased() + listing.store.rawValue
                : listing.link.lowercased()
            if seen.insert(key).inserted { unique.append(listing) }
        }
        return unique
    }

    private static func searchOnce(query: String, config: SearchConfig, baseQuery: String) async throws -> [ProductListing] {
        switch config.searchProvider {
        case .serpApi: return try await serpApi(query: query, config: config, baseQuery: baseQuery)
        case .serper: return try await serper(query: query, config: config, baseQuery: baseQuery)
        }
    }

    private static func serpApi(query: String, config: SearchConfig, baseQuery: String) async throws -> [ProductListing] {
        var components = URLComponents(string: "https://serpapi.com/search.json")
        components?.queryItems = [
            URLQueryItem(name: "engine", value: "google_shopping"),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "gl", value: "sa"),
            URLQueryItem(name: "hl", value: "ar"),
            URLQueryItem(name: "api_key", value: config.searchKey)
        ]
        guard let url = components?.url else { throw LaqtaError.badResponse("رابط بحث غير صالح") }
        let (data, response) = try await perform(URLRequest(url: url))
        try HTTP.checkStatus(response, data: data)
        let json = try HTTP.jsonObject(from: data)
        if let error = json["error"] as? String { throw LaqtaError.badResponse(error) }
        let raw = json["shopping_results"] as? [[String: Any]] ?? []
        var listings: [ProductListing] = []
        for item in raw {
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            let link = (item["link"] as? String) ?? (item["product_link"] as? String) ?? ""
            let source = (item["source"] as? String) ?? ""
            let store = Store.detect(link: link, source: source)
            let priceSAR = await serpApiPriceSAR(item: item)
            if store == .other && priceSAR == nil { continue }
            listings.append(ProductListing(
                title: title, store: store, priceSAR: priceSAR, link: link,
                thumbnailURL: item["thumbnail"] as? String,
                rating: (item["rating"] as? NSNumber)?.doubleValue,
                reviewCount: (item["reviews"] as? NSNumber)?.intValue,
                matchScore: matchScore(query: baseQuery, title: title)
            ))
        }
        return listings
    }

    private static func serpApiPriceSAR(item: [String: Any]) async -> Double? {
        let priceText = item["price"] as? String
        if let extracted = (item["extracted_price"] as? NSNumber)?.doubleValue, extracted > 0 {
            let currency = priceText.map { PriceParser.detectCurrency(in: $0) } ?? "SAR"
            return await CurrencyService.convertToSAR(amount: extracted, currency: currency)
        }
        if let priceText, let parsed = PriceParser.parse(priceText) {
            return await CurrencyService.convertToSAR(amount: parsed.amount, currency: parsed.currency)
        }
        return nil
    }

    private static func serper(query: String, config: SearchConfig, baseQuery: String) async throws -> [ProductListing] {
        guard let url = URL(string: "https://google.serper.dev/shopping") else {
            throw LaqtaError.badResponse("رابط بحث غير صالح")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(config.searchKey, forHTTPHeaderField: "X-API-KEY")
        let body: [String: Any] = ["q": query, "gl": "sa", "hl": "ar", "num": 20]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await perform(request)
        try HTTP.checkStatus(response, data: data)
        let json = try HTTP.jsonObject(from: data)
        let raw = json["shopping"] as? [[String: Any]] ?? []
        var listings: [ProductListing] = []
        for item in raw {
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            let link = (item["link"] as? String) ?? ""
            let source = (item["source"] as? String) ?? ""
            let store = Store.detect(link: link, source: source)
            let priceSAR = await parsedPriceSAR(priceText: item["price"] as? String)
            if store == .other && priceSAR == nil { continue }
            listings.append(ProductListing(
                title: title, store: store, priceSAR: priceSAR, link: link,
                thumbnailURL: (item["imageUrl"] as? String) ?? (item["thumbnail"] as? String),
                rating: (item["rating"] as? NSNumber)?.doubleValue,
                reviewCount: (item["ratingCount"] as? NSNumber)?.intValue,
                matchScore: matchScore(query: baseQuery, title: title)
            ))
        }
        return listings
    }

    private static func parsedPriceSAR(priceText: String?) async -> Double? {
        guard let priceText, let parsed = PriceParser.parse(priceText) else { return nil }
        return await CurrencyService.convertToSAR(amount: parsed.amount, currency: parsed.currency)
    }

    private static func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await HTTP.session().data(for: request)
        } catch {
            throw LaqtaError.network(error.localizedDescription)
        }
    }

    static func matchScore(query: String, title: String) -> Double {
        let queryTokens = Set(query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        guard !queryTokens.isEmpty else { return 0 }
        let titleTokens = Set(title.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        return Double(queryTokens.intersection(titleTokens).count) / Double(queryTokens.count)
    }
}

// MARK: - Demo data

enum DemoService {
    /// FNV-1a hash, stable across launches (unlike hashValue).
    private static func stableHash(_ string: String) -> Int {
        var hash: UInt64 = 1469598103934665603
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return Int(hash % 1_000_000_007)
    }

    private struct DemoProduct {
        var detected: DetectedProduct
        var prices: [Store: Double]
        var ratings: [Store: Double]
    }

    static func outcome(query: String, isBarcode: Bool) -> SearchOutcome {
        let product = pick(query: query, isBarcode: isBarcode)
        let listings = listings(for: product, query: product.detected.searchQuery, seed: 0)
        return SearchOutcome(detected: product.detected, listings: listings,
                             query: product.detected.searchQuery, isDemo: true, isBarcode: isBarcode)
    }

    static func refreshListings(query: String, seed: Int) -> [ProductListing] {
        let product = pick(query: query, isBarcode: false)
        return listings(for: product, query: query, seed: seed)
    }

    private static func listings(for product: DemoProduct, query: String, seed: Int) -> [ProductListing] {
        Store.priority.compactMap { store in
            guard let base = product.prices[store] else { return nil }
            var price = base
            if seed != 0 {
                // Deterministic-ish variation so refresh shows movement.
                let hash = stableHash(query + store.rawValue + "\(seed)")
                let factor = 0.92 + Double(hash % 15) / 100.0  // 0.92 ... 1.06
                price = (base * factor).rounded()
            }
            return ProductListing(
                title: "\(product.detected.nameAR) — \(product.detected.brand) \(product.detected.model)",
                store: store,
                priceSAR: price,
                link: DeepLinks.searchURL(store: store, query: query),
                thumbnailURL: nil,
                rating: product.ratings[store],
                reviewCount: 120 + (stableHash(store.rawValue) % 2400),
                matchScore: 0.9
            )
        }
        .sorted { ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity) }
    }

    private static let sonyHeadphones: DemoProduct = DemoProduct(
            detected: DetectedProduct(
                nameEN: "Sony WH-1000XM5 Wireless Noise Cancelling Headphones",
                nameAR: "سماعات سوني WH-1000XM5 اللاسلكية بخاصية إلغاء الضوضاء",
                brand: "Sony", model: "WH-1000XM5", category: "سماعات",
                attributes: ["إلغاء ضوضاء", "بلوتوث", "30 ساعة بطارية"], confidence: 0.96),
            prices: [.amazon: 1249, .noon: 1299, .shein: 1399, .aliexpress: 1085, .trendyol: 1175, .temu: 1149],
            ratings: [.amazon: 4.8, .noon: 4.7, .shein: 4.2, .aliexpress: 4.6, .trendyol: 4.5, .temu: 4.3]
        )

    private static let appleWatch: DemoProduct = DemoProduct(
            detected: DetectedProduct(
                nameEN: "Apple Watch Series 9 GPS 45mm",
                nameAR: "ساعة آبل واتش سيريس 9 مقاس 45مم",
                brand: "Apple", model: "Watch Series 9", category: "ساعات ذكية",
                attributes: ["GPS", "45مم", "مقاومة للماء"], confidence: 0.94),
            prices: [.amazon: 1599, .noon: 1649, .shein: 1799, .aliexpress: 1420, .trendyol: 1510, .temu: 1485],
            ratings: [.amazon: 4.9, .noon: 4.8, .shein: 4.1, .aliexpress: 4.5, .trendyol: 4.4, .temu: 4.2]
        )

    private static let nikeSneakers: DemoProduct = DemoProduct(
            detected: DetectedProduct(
                nameEN: "Nike Air Force 1 '07 White Sneakers",
                nameAR: "حذاء نايكي إير فورس 1 الأبيض",
                brand: "Nike", model: "Air Force 1 '07", category: "أحذية",
                attributes: ["جلد", "أبيض", "رياضي"], confidence: 0.92),
            prices: [.amazon: 449, .noon: 479, .shein: 329, .aliexpress: 285, .trendyol: 365, .temu: 299],
            ratings: [.amazon: 4.7, .noon: 4.6, .shein: 4.3, .aliexpress: 4.4, .trendyol: 4.5, .temu: 4.1]
        )

    private static let iPhone: DemoProduct = DemoProduct(
            detected: DetectedProduct(
                nameEN: "iPhone 15 Pro 256GB Titanium",
                nameAR: "آيفون 15 برو 256 جيجا تيتانيوم",
                brand: "Apple", model: "iPhone 15 Pro", category: "جوالات",
                attributes: ["256 جيجا", "تيتانيوم", "5G"], confidence: 0.95),
            prices: [.amazon: 4599, .noon: 4649, .shein: 4999, .aliexpress: 4380, .trendyol: 4490, .temu: 4449],
            ratings: [.amazon: 4.9, .noon: 4.8, .shein: 4.0, .aliexpress: 4.6, .trendyol: 4.5, .temu: 4.2]
        )

    private static let diorPerfume: DemoProduct = DemoProduct(
            detected: DetectedProduct(
                nameEN: "Dior Sauvage Eau de Parfum 100ml",
                nameAR: "عطر ديور سوفاج 100 مل",
                brand: "Dior", model: "Sauvage EDP", category: "عطور",
                attributes: ["100 مل", "رجالي", "ثبات عالٍ"], confidence: 0.91),
            prices: [.amazon: 585, .noon: 615, .shein: 499, .aliexpress: 420, .trendyol: 465, .temu: 445],
            ratings: [.amazon: 4.8, .noon: 4.7, .shein: 4.4, .aliexpress: 4.3, .trendyol: 4.6, .temu: 4.2]
        )

    private static func pick(query: String, isBarcode: Bool) -> DemoProduct {
        let q = query.lowercased()
        if isBarcode || q.contains("sony") || q.contains("سماع") || q.contains("headphone") || q.contains("xm5") {
            return sonyHeadphones
        }
        if q.contains("watch") || q.contains("ساعة") || q.contains("ساعه") {
            return appleWatch
        }
        if q.contains("nike") || q.contains("حذاء") || q.contains("shoe") || q.contains("sneaker") {
            return nikeSneakers
        }
        if q.contains("iphone") || q.contains("آيفون") || q.contains("ايفون") || q.contains("جوال") {
            return iPhone
        }
        if q.contains("perfume") || q.contains("عطر") {
            return diorPerfume
        }
        return genericProduct(query: query)
    }

    private static func genericProduct(query: String) -> DemoProduct {
        // Generic demo product built around whatever was searched.
        let title = query.isEmpty ? "منتج تجريبي" : query
        let base = Double(149 + (stableHash(title) % 750))
        let prices: [Store: Double] = [
            .amazon: base, .noon: base * 1.04, .shein: base * 0.88,
            .aliexpress: base * 0.79, .trendyol: base * 0.93, .temu: base * 0.84
        ]
        let ratings: [Store: Double] = [
            .amazon: 4.6, .noon: 4.5, .shein: 4.2,
            .aliexpress: 4.4, .trendyol: 4.3, .temu: 4.1
        ]
        let detected = DetectedProduct(
            nameEN: title, nameAR: title, brand: "", model: "",
            category: "منتجات عامة", attributes: ["وضع تجريبي"], confidence: 0.85)
        return DemoProduct(detected: detected, prices: prices, ratings: ratings)
    }

}

// MARK: - Orchestrator

enum SearchEngine {
    static func search(image: UIImage?, barcode: String?, textQuery: String?,
                       config: SearchConfig) async throws -> SearchOutcome {
        let trimmedText = textQuery?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Demo mode, or no price-search key yet: show demo results instead
        // of a dead-end error, so the app always works out of the box.
        if config.demoMode || config.searchKey.isEmpty {
            let query = barcode ?? (trimmedText.isEmpty ? "Sony WH-1000XM5" : trimmedText)
            // Small delay so the skeleton shimmer is visible and feels real.
            try? await Task.sleep(nanoseconds: 900_000_000)
            return DemoService.outcome(query: query, isBarcode: barcode != nil)
        }

        let detected: DetectedProduct
        let query: String
        if let barcode, !barcode.isEmpty {
            query = barcode
            detected = DetectedProduct(nameEN: "Barcode \(barcode)", nameAR: "باركود \(barcode)",
                                       brand: "", model: barcode, category: "باركود",
                                       attributes: ["مطابقة دقيقة"], confidence: 1)
        } else if let image {
            detected = try await VisionService.identify(image: image, config: config)
            query = detected.searchQuery
        } else {
            query = trimmedText
            detected = .placeholder(query: trimmedText)
        }
        guard !query.isEmpty else {
            throw LaqtaError.badResponse("أدخل اسم منتج أو صوّره أولًا")
        }
        let listings = try await ShoppingService.search(query: query, config: config)
        return SearchOutcome(detected: detected, listings: listings, query: query,
                             isDemo: false, isBarcode: barcode != nil)
    }

    static func refreshListings(query: String, config: SearchConfig, seed: Int) async throws -> [ProductListing] {
        if config.demoMode || config.searchKey.isEmpty {
            try? await Task.sleep(nanoseconds: 700_000_000)
            return DemoService.refreshListings(query: query, seed: seed)
        }
        return try await ShoppingService.search(query: query, config: config)
    }
}

// MARK: - Search session (drives the results sheet)

@MainActor
final class SearchSession: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case done
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var outcome: SearchOutcome?

    private var task: Task<Void, Never>?

    func start(image: UIImage?, barcode: String?, textQuery: String?,
               config: SearchConfig, history: HistoryStore) {
        task?.cancel()
        phase = .loading
        outcome = nil
        task = Task {
            do {
                // Image resizing/encoding and network work run off the
                // main actor so the UI never freezes after capture.
                let (result, thumbnail) = try await Task.detached(priority: .userInitiated) {
                    let outcome = try await SearchEngine.search(
                        image: image, barcode: barcode, textQuery: textQuery, config: config)
                    let thumb = image?.resized(maxDimension: 240).jpegData(compressionQuality: 0.6)
                    return (outcome, thumb)
                }.value
                if Task.isCancelled { return }
                outcome = result
                phase = .done
                Haptics.success()
                history.add(HistoryEntry(
                    id: UUID(),
                    title: result.detected.displayTitle,
                    query: result.query,
                    lowestPriceSAR: result.cheapest?.priceSAR,
                    storeRaw: result.cheapest?.store.rawValue,
                    date: Date(),
                    thumbnailData: thumbnail
                ))
            } catch {
                if Task.isCancelled { return }
                phase = .failed(error.localizedDescription)
                Haptics.warning()
            }
        }
    }

    func cancel() {
        task?.cancel()
        if phase == .loading { phase = .idle }
    }
}
