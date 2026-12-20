import SwiftUI
import CryptoKit

struct ToolsView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        toolLink(
                            title: "مولّد التجزئة والمقارنة",
                            subtitle: "SHA-256 وSHA-512 وMD5 مع التحقق من التطابق",
                            symbol: "number.square.fill",
                            color: Theme.emerald
                        ) { HashToolView() }

                        toolLink(
                            title: "الترميز وفك الترميز",
                            subtitle: "Base64 وURL وHexadecimal في الاتجاهين",
                            symbol: "arrow.left.arrow.right.square.fill",
                            color: Theme.cyan
                        ) { EncoderToolView() }

                        toolLink(
                            title: "فاحص JWT",
                            subtitle: "فك ترويسة وحمولة الرمز محليًا وفحص انتهائه",
                            symbol: "ticket.fill",
                            color: Theme.warning
                        ) { JWTToolView() }

                        toolLink(
                            title: "حاسبة الشبكة الفرعية IPv4",
                            subtitle: "الشبكة والبث والقناع ونطاق المضيفين من CIDR",
                            symbol: "network",
                            color: Theme.emerald
                        ) { SubnetToolView() }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("أدوات الفحص والتشفير")
        }
    }

    private func toolLink<Destination: View>(
        title: String,
        subtitle: String,
        symbol: String,
        color: Color,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.cardElevated)
                        .frame(width: 50, height: 50)
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundColor(color)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(Theme.primaryText)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.secondaryText)
            }
            .hissnCard()
        }
        .buttonStyle(.plain)
    }
}

private struct ToolScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    content
                }
                .padding(16)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func hexString<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
    digest.map { String(format: "%02x", $0) }.joined()
}

// MARK: - Hash

private struct HashToolView: View {
    @State private var input = ""
    @State private var compare = ""

    private var data: Data { Data(input.utf8) }
    private var sha256: String { hexString(SHA256.hash(data: data)) }
    private var sha512: String { hexString(SHA512.hash(data: data)) }
    private var md5: String { hexString(Insecure.MD5.hash(data: data)) }

    private var compareState: (matched: Bool, algorithm: String)? {
        let candidate = compare
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !candidate.isEmpty else { return nil }
        if candidate == sha256 { return (true, "SHA-256") }
        if candidate == sha512 { return (true, "SHA-512") }
        if candidate == md5 { return (true, "MD5") }
        return (false, "")
    }

    var body: some View {
        ToolScreen(title: "التجزئة والمقارنة") {
            VStack(alignment: .leading, spacing: 16) {
                HissnTextEditor(title: "النص المراد تجزئته", text: $input, minHeight: 80)

                hashRow(name: "SHA-256", value: sha256)
                hashRow(name: "SHA-512", value: sha512)
                hashRow(name: "MD5", value: md5)

                Text("MD5 غير آمنة لأغراض الحماية، وتُعرض هنا للتوافق والفحص فقط.")
                    .font(.footnote)
                    .foregroundColor(Theme.warning)
            }
            .hissnCard()

            VStack(alignment: .leading, spacing: 12) {
                HissnTextEditor(title: "قارن مع تجزئة أخرى", text: $compare, minHeight: 60, monospaced: true)

                if let state = compareState {
                    HStack(spacing: 10) {
                        Image(systemName: state.matched ? "checkmark.seal.fill" : "xmark.seal.fill")
                            .foregroundColor(state.matched ? Theme.emerald : Theme.danger)
                        Text(state.matched
                             ? "متطابقة مع \(state.algorithm)"
                             : "غير متطابقة مع أي من التجزئات أعلاه")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(state.matched ? Theme.emerald : Theme.danger)
                        Spacer()
                    }
                    .padding(12)
                    .background(
                        (state.matched ? Theme.emerald : Theme.danger).opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(state.matched ? Theme.emerald : Theme.danger, lineWidth: 1)
                    )
                }
            }
            .hissnCard()
        }
    }

    private func hashRow(name: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name)
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(Theme.cyan)
                Spacer()
                CopyButton(value: value)
            }
            Text(value)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(Theme.primaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

// MARK: - Encoder / Decoder

private enum EncodingKind: String, CaseIterable, Identifiable {
    case base64 = "Base64"
    case url = "URL"
    case hex = "Hex"
    var id: String { rawValue }
}

private struct EncoderToolView: View {
    @State private var kind: EncodingKind = .base64
    @State private var decoding = false
    @State private var input = ""

    private var output: Result<String, EncodingError> {
        guard !input.isEmpty else { return .success("") }
        return decoding ? decode(input) : encode(input)
    }

    var body: some View {
        ToolScreen(title: "الترميز وفك الترميز") {
            VStack(alignment: .leading, spacing: 16) {
                Picker("النوع", selection: $kind) {
                    ForEach(EncodingKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                Picker("الاتجاه", selection: $decoding) {
                    Text("ترميز").tag(false)
                    Text("فك ترميز").tag(true)
                }
                .pickerStyle(.segmented)

                HissnTextEditor(
                    title: decoding ? "النص المرمّز" : "النص الأصلي",
                    text: $input,
                    minHeight: 90,
                    monospaced: true
                )

                HStack {
                    Spacer()
                    Button {
                        if case .success(let value) = output, !value.isEmpty {
                            input = value
                            decoding.toggle()
                            Haptics.tap()
                        }
                    } label: {
                        Label("تبديل الاتجاه", systemImage: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.cyan)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(decoding ? "النص المفكوك" : "النص المرمّز")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.secondaryText)
                        Spacer()
                        if case .success(let value) = output, !value.isEmpty {
                            CopyButton(value: value)
                        }
                    }

                    switch output {
                    case .success(let value):
                        Text(value.isEmpty ? "ستظهر النتيجة هنا فورًا" : value)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundColor(value.isEmpty ? Theme.secondaryText : Theme.primaryText)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(12)
                            .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    case .failure(let error):
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(Theme.danger)
                            Text(error.message)
                                .font(.subheadline)
                                .foregroundColor(Theme.danger)
                            Spacer()
                        }
                        .padding(12)
                        .background(Theme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.danger, lineWidth: 1)
                        )
                    }
                }
            }
            .hissnCard()
        }
    }

    private struct EncodingError: Error {
        let message: String
    }

    private func encode(_ text: String) -> Result<String, EncodingError> {
        switch kind {
        case .base64:
            return .success(Data(text.utf8).base64EncodedString())
        case .url:
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            guard let encoded = text.addingPercentEncoding(withAllowedCharacters: allowed) else {
                return .failure(EncodingError(message: "تعذّر ترميز النص كرابط."))
            }
            return .success(encoded)
        case .hex:
            return .success(text.utf8.map { String(format: "%02x", $0) }.joined())
        }
    }

    private func decode(_ text: String) -> Result<String, EncodingError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .base64:
            let compact = trimmed.filter { !$0.isWhitespace }
            guard let data = Data(base64Encoded: compact),
                  let decoded = String(data: data, encoding: .utf8) else {
                return .failure(EncodingError(message: "إدخال Base64 غير صالح أو لا يمثل نصًا."))
            }
            return .success(decoded)
        case .url:
            guard let decoded = trimmed.removingPercentEncoding else {
                return .failure(EncodingError(message: "إدخال URL غير صالح، تحقق من رموز %."))
            }
            return .success(decoded)
        case .hex:
            let compact = trimmed.filter { !$0.isWhitespace }
            guard compact.count % 2 == 0 else {
                return .failure(EncodingError(message: "يجب أن يكون طول Hex زوجيًا."))
            }
            var bytes: [UInt8] = []
            var index = compact.startIndex
            while index < compact.endIndex {
                let next = compact.index(index, offsetBy: 2)
                guard let byte = UInt8(compact[index..<next], radix: 16) else {
                    return .failure(EncodingError(message: "إدخال Hex غير صالح، استخدم 0-9 وa-f فقط."))
                }
                bytes.append(byte)
                index = next
            }
            guard let decoded = String(bytes: bytes, encoding: .utf8) else {
                return .failure(EncodingError(message: "البيانات المفكوكة لا تمثل نصًا صالحًا."))
            }
            return .success(decoded)
        }
    }
}

// MARK: - JWT

private struct JWTToolView: View {
    @State private var input = ""

    var body: some View {
        ToolScreen(title: "فاحص JWT") {
            VStack(alignment: .leading, spacing: 16) {
                HissnTextEditor(title: "الصق الرمز JWT", text: $input, minHeight: 90, monospaced: true)

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundColor(Theme.warning)
                    Text("يُفك الرمز محليًا على جهازك فقط، ولا يتم التحقق من التوقيع الرقمي. لا تثق بمحتوى رمز لم تتحقق جهة موثوقة من توقيعه.")
                        .font(.footnote)
                        .foregroundColor(Theme.primaryText)
                    Spacer()
                }
                .padding(12)
                .background(Theme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .hissnCard()

            if !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                switch JWTParser.parse(input) {
                case .failure(let error):
                    HStack(spacing: 10) {
                        Image(systemName: "xmark.seal.fill")
                            .foregroundColor(Theme.danger)
                        Text(error.message)
                            .font(.subheadline)
                            .foregroundColor(Theme.danger)
                        Spacer()
                    }
                    .hissnCard()
                case .success(let jwt):
                    jwtSection(title: "الترويسة Header", json: jwt.headerJSON)
                    jwtSection(title: "الحمولة Payload", json: jwt.payloadJSON)
                    claimsCard(jwt)
                }
            }
        }
    }

    private func jwtSection(title: String, json: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundColor(Theme.primaryText)
                Spacer()
                CopyButton(value: json)
            }
            Text(json)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(Theme.primaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .hissnCard()
    }

    private func claimsCard(_ jwt: ParsedJWT) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("التواريخ الزمنية")
                .font(.headline)
                .foregroundColor(Theme.primaryText)

            if let exp = jwt.expiresAt {
                let expired = exp < Date()
                HStack(spacing: 10) {
                    Image(systemName: expired ? "clock.badge.xmark.fill" : "clock.badge.checkmark.fill")
                        .foregroundColor(expired ? Theme.danger : Theme.emerald)
                    Text(expired ? "الرمز منتهي الصلاحية" : "الرمز ضمن مدة صلاحيته")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(expired ? Theme.danger : Theme.emerald)
                    Spacer()
                }
                claimRow("انتهاء الصلاحية exp", date: exp)
            } else {
                Text("لا يحتوي الرمز على تاريخ انتهاء exp.")
                    .font(.subheadline)
                    .foregroundColor(Theme.secondaryText)
            }

            if let iat = jwt.issuedAt {
                claimRow("وقت الإصدار iat", date: iat)
            }
            if let nbf = jwt.notBefore {
                claimRow("لا يصلح قبل nbf", date: nbf)
            }
        }
        .hissnCard()
    }

    private func claimRow(_ title: String, date: Date) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
            Spacer()
            Text(Self.dateFormatter.string(from: date))
                .font(.subheadline)
                .foregroundColor(Theme.primaryText)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct ParsedJWT {
    let headerJSON: String
    let payloadJSON: String
    let expiresAt: Date?
    let issuedAt: Date?
    let notBefore: Date?
}

private enum JWTParser {
    struct ParseError: Error {
        let message: String
    }

    static func parse(_ token: String) -> Result<ParsedJWT, ParseError> {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else {
            return .failure(ParseError(message: "رمز JWT غير صالح: يجب أن يتكون من ثلاثة أجزاء مفصولة بنقاط."))
        }
        guard let header = decodeSegment(String(parts[0])),
              let payload = decodeSegment(String(parts[1])) else {
            return .failure(ParseError(message: "تعذّر فك ترميز أجزاء الرمز، قد يكون تالفًا أو مقصوصًا."))
        }
        return .success(ParsedJWT(
            headerJSON: header.json,
            payloadJSON: payload.json,
            expiresAt: dateClaim(payload.object, key: "exp"),
            issuedAt: dateClaim(payload.object, key: "iat"),
            notBefore: dateClaim(payload.object, key: "nbf")
        ))
    }

    private static func decodeSegment(_ segment: String) -> (json: String, object: [String: Any])? {
        var base64 = segment
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any],
              let pretty = try? JSONSerialization.data(
                withJSONObject: dictionary,
                options: [.prettyPrinted, .sortedKeys]
              ),
              let json = String(data: pretty, encoding: .utf8) else {
            return nil
        }
        return (json, dictionary)
    }

    private static func dateClaim(_ object: [String: Any], key: String) -> Date? {
        guard let number = object[key] as? NSNumber else { return nil }
        return Date(timeIntervalSince1970: number.doubleValue)
    }
}

// MARK: - Subnet

private struct SubnetToolView: View {
    @State private var input = "192.168.1.10/24"

    var body: some View {
        ToolScreen(title: "حاسبة الشبكة الفرعية") {
            VStack(alignment: .leading, spacing: 16) {
                HissnTextField(
                    title: "عنوان IP مع البادئة CIDR",
                    text: $input,
                    placeholder: "192.168.1.10/24",
                    keyboard: .numbersAndPunctuation
                )

                switch SubnetCalculator.calculate(input) {
                case .failure(let error):
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(Theme.danger)
                        Text(error.message)
                            .font(.subheadline)
                            .foregroundColor(Theme.danger)
                        Spacer()
                    }
                    .padding(12)
                    .background(Theme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                case .success(let result):
                    VStack(spacing: 10) {
                        resultRow("عنوان الشبكة", value: result.network)
                        resultRow("عنوان البث", value: result.broadcast)
                        resultRow("قناع الشبكة الفرعية", value: result.mask)
                        resultRow("القناع العكسي Wildcard", value: result.wildcard)
                        resultRow("نطاق المضيفين القابل للاستخدام", value: result.hostRange)
                        resultRow("إجمالي العناوين", value: "\(result.totalHosts)")
                        resultRow("المضيفون القابلون للاستخدام", value: "\(result.usableHosts)")
                    }
                    if result.prefix >= 31 {
                        Text(result.prefix == 32
                             ? "بادئة /32 تعني مضيفًا واحدًا محددًا."
                             : "بادئة /31 تُستخدم عادة لروابط نقطة لنقطة، وكلا العنوانين قابل للاستخدام.")
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryText)
                    }
                }
            }
            .hissnCard()
        }
    }

    private func resultRow(_ title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                .foregroundColor(Theme.primaryText)
                .textSelection(.enabled)
            CopyButton(value: value)
        }
        .padding(.vertical, 2)
    }
}

private struct SubnetResult {
    let prefix: Int
    let network: String
    let broadcast: String
    let mask: String
    let wildcard: String
    let hostRange: String
    let totalHosts: UInt64
    let usableHosts: UInt64
}

private enum SubnetCalculator {
    struct CalcError: Error {
        let message: String
    }

    static func calculate(_ input: String) -> Result<SubnetResult, CalcError> {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 else {
            return .failure(CalcError(message: "أدخل العنوان بصيغة IP/بادئة، مثال: 192.168.1.10/24"))
        }
        guard let prefix = Int(parts[1]), (0...32).contains(prefix) else {
            return .failure(CalcError(message: "البادئة يجب أن تكون عددًا بين 0 و32."))
        }

        let octets = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else {
            return .failure(CalcError(message: "عنوان IPv4 يجب أن يتكون من أربع خانات مفصولة بنقاط."))
        }
        var ip: UInt32 = 0
        for octet in octets {
            guard let value = UInt32(octet), value <= 255,
                  octet.allSatisfy({ $0.isNumber }) else {
                return .failure(CalcError(message: "كل خانة في العنوان يجب أن تكون عددًا بين 0 و255."))
            }
            ip = (ip << 8) | value
        }

        let mask: UInt32 = prefix == 0 ? 0 : UInt32.max << (32 - prefix)
        let wildcard = ~mask
        let network = ip & mask
        let broadcast = network | wildcard

        let total: UInt64 = prefix == 0 ? 4_294_967_296 : UInt64(1) << UInt64(32 - prefix)
        let usable: UInt64
        let range: String
        switch prefix {
        case 32:
            usable = 1
            range = "\(string(ip)) – \(string(ip))"
        case 31:
            usable = 2
            range = "\(string(network)) – \(string(broadcast))"
        default:
            usable = total - 2
            range = "\(string(network + 1)) – \(string(broadcast - 1))"
        }

        return .success(SubnetResult(
            prefix: prefix,
            network: string(network),
            broadcast: string(broadcast),
            mask: string(mask),
            wildcard: string(wildcard),
            hostRange: range,
            totalHosts: total,
            usableHosts: usable
        ))
    }

    private static func string(_ value: UInt32) -> String {
        "\((value >> 24) & 0xFF).\((value >> 16) & 0xFF).\((value >> 8) & 0xFF).\(value & 0xFF)"
    }
}
