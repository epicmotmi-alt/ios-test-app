import SwiftUI
import Security

struct PasswordLabView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        GeneratorCard()
                        AnalyzerCard()
                    }
                    .padding(16)
                }
            }
            .navigationTitle("مختبر كلمات المرور")
        }
    }
}

// MARK: - Secure randomness

enum SecureRandom {
    /// Uniform index in 0..<upperBound using rejection sampling.
    static func index(upperBound: Int) -> Int {
        precondition(upperBound > 0 && upperBound <= 256)
        let limit = 256 - (256 % upperBound)
        var byte: UInt8 = 0
        while true {
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &byte)
            if status == errSecSuccess && Int(byte) < limit {
                return Int(byte) % upperBound
            }
        }
    }

    static func pick<T>(_ array: [T]) -> T {
        array[index(upperBound: array.count)]
    }
}

// MARK: - Generator

private struct GeneratorCard: View {
    @StateObject private var clipboard = SecureClipboard()

    @State private var mode = 0 // 0 password, 1 passphrase
    @State private var length: Double = 20
    @State private var useUppercase = true
    @State private var useNumbers = true
    @State private var useSymbols = true
    @State private var excludeAmbiguous = false

    @State private var wordCount: Double = 5
    @State private var separator = "-"
    @State private var capitalizeWords = false

    @State private var generated = ""
    @State private var generatedEntropy: Double = 0

    private let separators = ["-", ".", "_", " "]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("المولّد", systemImage: "wand.and.stars")
                .font(.headline)
                .foregroundColor(Theme.primaryText)

            Picker("النوع", selection: $mode) {
                Text("كلمة مرور").tag(0)
                Text("عبارة مرور").tag(1)
            }
            .pickerStyle(.segmented)
            .onChange(of: mode) { _ in regenerate() }

            // Result
            VStack(alignment: .leading, spacing: 8) {
                Text(generated.isEmpty ? "—" : generated)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundColor(Theme.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("الإنتروبيا التقريبية: \(Int(generatedEntropy.rounded())) بت")
                        .font(.footnote)
                        .foregroundColor(Theme.secondaryText)
                    Spacer()
                    if clipboard.secondsRemaining != nil {
                        Text("سيُمسح النسخ بعد \(clipboard.secondsRemaining ?? 0) ثانية")
                            .font(.footnote)
                            .foregroundColor(Theme.cyan)
                    }
                }
            }
            .padding(14)
            .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )

            HStack(spacing: 12) {
                Button {
                    regenerate()
                    Haptics.medium()
                } label: {
                    Label("توليد جديد", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Theme.emerald, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Button {
                    clipboard.copy(generated)
                } label: {
                    Label("نسخ آمن", systemImage: "doc.on.doc.fill")
                        .font(.headline)
                        .foregroundColor(Theme.cyan)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.stroke, lineWidth: 1)
                        )
                }
                .disabled(generated.isEmpty)
            }

            if mode == 0 {
                passwordOptions
            } else {
                passphraseOptions
            }
        }
        .hissnCard()
        .onAppear {
            if generated.isEmpty { regenerate() }
        }
    }

    private var passwordOptions: some View {
        VStack(spacing: 12) {
            HStack {
                Text("الطول")
                    .foregroundColor(Theme.primaryText)
                Spacer()
                Text("\(Int(length)) حرفًا")
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(Theme.cyan)
            }
            Slider(value: $length, in: 8...64, step: 1)
                .tint(Theme.emerald)
                .onChange(of: length) { _ in regenerate() }

            optionToggle("أحرف كبيرة (A-Z)", isOn: $useUppercase)
            optionToggle("أرقام (0-9)", isOn: $useNumbers)
            optionToggle("رموز (!@#$…)", isOn: $useSymbols)
            optionToggle("استبعاد الأحرف الملتبسة (l, 1, I, O, 0)", isOn: $excludeAmbiguous)
        }
    }

    private var passphraseOptions: some View {
        VStack(spacing: 12) {
            HStack {
                Text("عدد الكلمات")
                    .foregroundColor(Theme.primaryText)
                Spacer()
                Text("\(Int(wordCount))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(Theme.cyan)
            }
            Slider(value: $wordCount, in: 3...8, step: 1)
                .tint(Theme.emerald)
                .onChange(of: wordCount) { _ in regenerate() }

            HStack {
                Text("الفاصل")
                    .foregroundColor(Theme.primaryText)
                Spacer()
                Picker("الفاصل", selection: $separator) {
                    Text("شرطة -").tag("-")
                    Text("نقطة .").tag(".")
                    Text("شرطة سفلية _").tag("_")
                    Text("مسافة").tag(" ")
                }
                .pickerStyle(.menu)
                .onChange(of: separator) { _ in regenerate() }
            }

            optionToggle("بدء كل كلمة بحرف كبير", isOn: $capitalizeWords)
        }
    }

    private func optionToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .foregroundColor(Theme.primaryText)
        }
        .tint(Theme.emerald)
        .onChange(of: isOn.wrappedValue) { _ in regenerate() }
    }

    private func regenerate() {
        if mode == 0 {
            generatePassword()
        } else {
            generatePassphrase()
        }
    }

    private func generatePassword() {
        var lower = Array("abcdefghijklmnopqrstuvwxyz")
        var upper = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var digits = Array("0123456789")
        var symbols = Array("!@#$%^&*()-_=+[]{};:,.<>?/")

        if excludeAmbiguous {
            let ambiguous: Set<Character> = ["l", "1", "I", "O", "0"]
            lower.removeAll { ambiguous.contains($0) }
            upper.removeAll { ambiguous.contains($0) }
            digits.removeAll { ambiguous.contains($0) }
            symbols.removeAll { ambiguous.contains($0) }
        }

        var classes: [[Character]] = [lower]
        if useUppercase { classes.append(upper) }
        if useNumbers { classes.append(digits) }
        if useSymbols { classes.append(symbols) }
        let pool = classes.flatMap { $0 }
        let count = Int(length)

        var candidate: [Character] = []
        for _ in 0..<1000 {
            candidate = (0..<count).map { _ in SecureRandom.pick(pool) }
            let satisfied = classes.allSatisfy { characterClass in
                candidate.contains { characterClass.contains($0) }
            }
            if satisfied { break }
        }

        generated = String(candidate)
        generatedEntropy = Double(count) * log2(Double(pool.count))
    }

    private func generatePassphrase() {
        let count = Int(wordCount)
        var words: [String] = []
        for _ in 0..<count {
            var word = SecureRandom.pick(Self.wordlist)
            if capitalizeWords {
                word = word.prefix(1).uppercased() + word.dropFirst()
            }
            words.append(word)
        }
        generated = words.joined(separator: separator)
        generatedEntropy = Double(count) * log2(Double(Self.wordlist.count))
    }

    private static let wordlist: [String] = [
        "apple", "river", "mountain", "falcon", "desert", "ocean", "forest", "thunder",
        "silver", "golden", "copper", "marble", "velvet", "harbor", "lantern", "compass",
        "willow", "cedar", "amber", "crystal", "emerald", "sapphire", "ruby", "pearl",
        "voyage", "meadow", "canyon", "glacier", "volcano", "island", "valley", "summit",
        "breeze", "storm", "rainbow", "sunset", "midnight", "aurora", "comet", "orbit",
        "anchor", "beacon", "castle", "bridge", "tower", "garden", "market", "temple",
        "saffron", "jasmine", "olive", "almond", "walnut", "hazel", "pepper", "ginger",
        "cobalt", "nickel", "quartz", "basalt", "granite", "onyx", "topaz", "garnet",
        "sahara", "oasis", "dune", "mirage", "caravan", "palm", "fig", "date"
    ]
}

// MARK: - Analyzer

private struct AnalyzerCard: View {
    @State private var input = ""

    private var analysis: PasswordAnalysis {
        PasswordAnalysis(password: input)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("محلّل القوة", systemImage: "gauge.with.needle.fill")
                .font(.headline)
                .foregroundColor(Theme.primaryText)

            HissnTextField(
                title: "جرّب كلمة مرور",
                text: $input,
                placeholder: "لن تُحفظ ولن تغادر جهازك",
                isSecure: true
            )

            if input.isEmpty {
                Text("اكتب كلمة مرور لعرض إنتروبيتها وزمن كسرها التقديري فورًا. التحليل يتم محليًا بالكامل.")
                    .font(.footnote)
                    .foregroundColor(Theme.secondaryText)
            } else {
                let result = analysis

                HStack(alignment: .firstTextBaseline) {
                    Text(result.strengthLabel)
                        .font(.title3.bold())
                        .foregroundColor(result.strengthColor)
                    Spacer()
                    Text("\(Int(result.entropy.rounded())) بت")
                        .font(.headline.monospacedDigit())
                        .foregroundColor(Theme.primaryText)
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Theme.cardElevated)
                        Capsule()
                            .fill(result.strengthColor)
                            .frame(width: geometry.size.width * result.meterFraction)
                    }
                }
                .frame(height: 10)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: result.entropy)

                VStack(spacing: 8) {
                    breakdownRow("أحرف صغيرة", count: result.lowerCount, pool: 26)
                    breakdownRow("أحرف كبيرة", count: result.upperCount, pool: 26)
                    breakdownRow("أرقام", count: result.digitCount, pool: 10)
                    breakdownRow("رموز", count: result.symbolCount, pool: 32)
                    Divider().background(Theme.stroke)
                    HStack {
                        Text("حجم مجموعة الأحرف")
                            .foregroundColor(Theme.secondaryText)
                        Spacer()
                        Text("\(result.poolSize)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(Theme.primaryText)
                    }
                    HStack {
                        Text("الطول")
                            .foregroundColor(Theme.secondaryText)
                        Spacer()
                        Text("\(input.count) حرفًا")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(Theme.primaryText)
                    }
                }
                .font(.subheadline)

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundColor(Theme.cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("زمن الكسر التقديري دون اتصال: \(result.crackTimeText)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.primaryText)
                        Text("بافتراض 10 مليارات محاولة في الثانية ومتوسط نصف فضاء البحث. تقدير تقريبي لا يراعي الأنماط المتوقعة.")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryText)
                    }
                    Spacer()
                }
                .padding(12)
                .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .hissnCard()
        .onChange(of: analysis.band) { _ in
            if !input.isEmpty { Haptics.tap() }
        }
    }

    private func breakdownRow(_ title: String, count: Int, pool: Int) -> some View {
        HStack {
            Image(systemName: count > 0 ? "checkmark.circle.fill" : "circle")
                .foregroundColor(count > 0 ? Theme.emerald : Theme.secondaryText)
            Text(title)
                .foregroundColor(Theme.primaryText)
            Spacer()
            Text(count > 0 ? "\(count) من مجموعة \(pool)" : "غير مستخدمة")
                .font(.footnote.monospacedDigit())
                .foregroundColor(Theme.secondaryText)
        }
    }
}

private struct PasswordAnalysis {
    let entropy: Double
    let poolSize: Int
    let lowerCount: Int
    let upperCount: Int
    let digitCount: Int
    let symbolCount: Int
    let band: Int

    init(password: String) {
        var lower = 0
        var upper = 0
        var digits = 0
        var symbols = 0
        var other = 0

        for scalar in password.unicodeScalars {
            switch scalar {
            case "a"..."z": lower += 1
            case "A"..."Z": upper += 1
            case "0"..."9": digits += 1
            case " ":
                symbols += 1
            default:
                if scalar.isASCII {
                    symbols += 1
                } else {
                    other += 1
                }
            }
        }

        var pool = 0
        if lower > 0 { pool += 26 }
        if upper > 0 { pool += 26 }
        if digits > 0 { pool += 10 }
        if symbols > 0 { pool += 32 }
        if other > 0 { pool += 100 }

        lowerCount = lower
        upperCount = upper
        digitCount = digits
        symbolCount = symbols + other
        poolSize = pool
        entropy = pool > 1 ? Double(password.count) * log2(Double(pool)) : 0

        switch entropy {
        case ..<28: band = 0
        case ..<36: band = 1
        case ..<60: band = 2
        case ..<80: band = 3
        case ..<100: band = 4
        default: band = 5
        }
    }

    var strengthLabel: String {
        switch band {
        case 0: return "ضعيفة جدًا"
        case 1: return "ضعيفة"
        case 2: return "متوسطة"
        case 3: return "قوية"
        case 4: return "قوية جدًا"
        default: return "ممتازة"
        }
    }

    var strengthColor: Color {
        switch band {
        case 0, 1: return Theme.danger
        case 2: return Theme.warning
        case 3: return Theme.cyan
        default: return Theme.emerald
        }
    }

    var meterFraction: CGFloat {
        CGFloat(min(entropy / 128.0, 1.0))
    }

    var crackTimeText: String {
        // Average guesses = 2^(entropy-1); rate = 10^10 guesses/second.
        let log10Seconds = (entropy - 1) * log10(2.0) - 10.0
        if log10Seconds < 0 { return "أقل من ثانية" }

        let seconds = pow(10.0, log10Seconds)
        let minute = 60.0
        let hour = 60.0 * minute
        let day = 24.0 * hour
        let year = 365.25 * day

        func format(_ value: Double) -> String {
            if value >= 100 { return "\(Int(value.rounded()))" }
            if value >= 10 { return String(format: "%.0f", value) }
            return String(format: "%.1f", value)
        }

        switch seconds {
        case ..<minute:
            return "نحو \(format(seconds)) ثانية"
        case ..<hour:
            return "نحو \(format(seconds / minute)) دقيقة"
        case ..<day:
            return "نحو \(format(seconds / hour)) ساعة"
        case ..<year:
            return "نحو \(format(seconds / day)) يوم"
        case ..<(year * 1_000):
            return "نحو \(format(seconds / year)) سنة"
        case ..<(year * 1_000_000):
            return "نحو \(format(seconds / (year * 1_000))) ألف سنة"
        case ..<(year * 1_000_000_000):
            return "نحو \(format(seconds / (year * 1_000_000))) مليون سنة"
        case ..<(year * 1_000_000_000_000):
            return "نحو \(format(seconds / (year * 1_000_000_000))) مليار سنة"
        default:
            let exponent = Int((log10Seconds - log10(year)).rounded())
            return "نحو 10^\(exponent) سنة"
        }
    }
}
