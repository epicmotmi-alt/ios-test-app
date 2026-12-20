import Foundation
import CryptoKit
import LocalAuthentication
import Security

enum VaultCategory: String, CaseIterable, Codable, Identifiable {
    case login
    case recovery
    case apiKey
    case note

    var id: String { rawValue }

    var title: String {
        switch self {
        case .login: return "تسجيلات دخول"
        case .recovery: return "أكواد استرداد"
        case .apiKey: return "مفاتيح API"
        case .note: return "ملاحظات آمنة"
        }
    }

    var symbol: String {
        switch self {
        case .login: return "person.crop.circle.badge.checkmark"
        case .recovery: return "key.viewfinder"
        case .apiKey: return "terminal.fill"
        case .note: return "note.text"
        }
    }
}

struct VaultItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var username: String
    var secret: String
    var notes: String
    var category: VaultCategory
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        username: String,
        secret: String,
        notes: String,
        category: VaultCategory,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.username = username
        self.secret = secret
        self.notes = notes
        self.category = category
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Encrypted vault: items are AES-GCM sealed with a 256-bit key kept in the
/// Keychain; only the ciphertext blob is stored in UserDefaults.
final class VaultStore: ObservableObject {
    @Published private(set) var items: [VaultItem] = []
    @Published private(set) var isUnlocked = false
    @Published var authError: String?
    @Published var lockWarning: String?

    private var key: SymmetricKey?

    private static let blobDefaultsKey = "hissn.vault.blob.v1"
    private static let keychainService = "com.epicmotmi.hissn.vault"
    private static let keychainAccount = "hissn.vault.key.v1"

    // MARK: - Locking

    func authenticate() {
        authError = nil
        let context = LAContext()
        context.localizedFallbackTitle = "استخدام رمز الجهاز"

        var policyError: NSError?
        let canEvaluate = context.canEvaluatePolicy(
            .deviceOwnerAuthentication,
            error: &policyError
        )

        guard canEvaluate else {
            if let policyError = policyError,
               policyError.code == LAError.passcodeNotSet.rawValue {
                // No passcode on the device: never brick the vault, but warn.
                lockWarning = "لا يوجد رمز قفل على هذا الجهاز، لذلك فُتحت الخزنة دون تحقق. فعّل رمز قفل وFace ID لحماية بياناتك."
                unlock()
            } else {
                authError = "تعذّر التحقق من الهوية على هذا الجهاز."
            }
            return
        }

        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "فتح الخزنة المشفرة"
        ) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if success {
                    self.lockWarning = nil
                    self.unlock()
                } else if let error = error as? LAError,
                          error.code == .userCancel || error.code == .systemCancel {
                    self.authError = nil
                } else {
                    self.authError = "فشل التحقق من الهوية. حاول مرة أخرى."
                }
            }
        }
    }

    func lock() {
        isUnlocked = false
        items = []
        key = nil
    }

    private func unlock() {
        do {
            key = try loadOrCreateKey()
            items = try loadItems()
            isUnlocked = true
            Haptics.success()
        } catch {
            authError = "تعذّر فك تشفير الخزنة. قد تكون البيانات تالفة."
            isUnlocked = false
        }
    }

    // MARK: - CRUD

    func add(_ item: VaultItem) {
        items.insert(item, at: 0)
        save()
    }

    func update(_ item: VaultItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        items[index] = updated
        save()
    }

    func delete(_ item: VaultItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func filtered(search: String, category: VaultCategory?) -> [VaultItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return items
            .filter { category == nil || $0.category == category }
            .filter { item in
                query.isEmpty
                    || item.title.localizedCaseInsensitiveContains(query)
                    || item.username.localizedCaseInsensitiveContains(query)
                    || item.notes.localizedCaseInsensitiveContains(query)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    // MARK: - Encryption

    private func save() {
        guard let key = key else { return }
        do {
            let data = try JSONEncoder().encode(items)
            let sealed = try AES.GCM.seal(data, using: key)
            guard let combined = sealed.combined else { return }
            UserDefaults.standard.set(
                combined.base64EncodedString(),
                forKey: Self.blobDefaultsKey
            )
        } catch {
            authError = "تعذّر حفظ الخزنة المشفرة."
        }
    }

    private func loadItems() throws -> [VaultItem] {
        guard let key = key,
              let base64 = UserDefaults.standard.string(forKey: Self.blobDefaultsKey),
              let combined = Data(base64Encoded: base64) else {
            return []
        }
        let box = try AES.GCM.SealedBox(combined: combined)
        let data = try AES.GCM.open(box, using: key)
        return try JSONDecoder().decode([VaultItem].self, from: data)
    }

    // MARK: - Keychain key

    private func loadOrCreateKey() throws -> SymmetricKey {
        if let existing = keychainRead() {
            return SymmetricKey(data: existing)
        }

        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw NSError(domain: "HissnVault", code: Int(status))
        }
        let keyData = Data(bytes)
        try keychainWrite(keyData)
        return SymmetricKey(data: keyData)
    }

    private func keychainRead() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private func keychainWrite(_ data: Data) throws {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: "HissnVault", code: Int(status))
        }
    }
}
