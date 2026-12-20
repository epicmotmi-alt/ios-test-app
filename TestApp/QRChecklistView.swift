import SwiftUI
import AVFoundation

struct QRChecklistView: View {
    @State private var section = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("القسم", selection: $section) {
                        Text("ماسح QR الآمن").tag(0)
                        Text("قائمة الحماية").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(16)

                    if section == 0 {
                        QRScannerSection()
                    } else {
                        ChecklistSection()
                    }
                }
            }
            .navigationTitle("ماسح QR والحماية")
        }
    }
}

// MARK: - Safe QR inspector

private struct QRScannerSection: View {
    @StateObject private var clipboard = SecureClipboard()
    @State private var scannedContent: String?
    @State private var cameraState: CameraState = .checking
    @State private var confirmingOpen = false
    @Environment(\.openURL) private var openURL

    private enum CameraState {
        case checking
        case authorized
        case denied
        case unavailable
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let content = scannedContent {
                    resultCard(content)
                } else {
                    scannerCard
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .foregroundColor(Theme.emerald)
                    Text("لا يفتح حصن أي رمز تلقائيًا. يعرض لك المحتوى كاملًا مع التحذيرات، وأنت تقرر النسخ أو الفتح.")
                        .font(.footnote)
                        .foregroundColor(Theme.secondaryText)
                    Spacer()
                }
                .hissnCard()
            }
            .padding(16)
        }
        .onAppear { prepareCamera() }
    }

    private var scannerCard: some View {
        VStack(spacing: 14) {
            switch cameraState {
            case .checking:
                ProgressView()
                    .frame(height: 300)
            case .authorized:
                QRScannerView { content in
                    scannedContent = content
                    Haptics.medium()
                }
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.emerald.opacity(0.6), lineWidth: 2)
                )
                Label("وجّه الكاميرا نحو رمز QR", systemImage: "qrcode.viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.secondaryText)
            case .denied:
                cameraMessage(
                    symbol: "camera.fill.badge.ellipsis",
                    title: "إذن الكاميرا مرفوض",
                    message: "فعّل إذن الكاميرا لحصن من إعدادات الجهاز حتى تتمكن من مسح رموز QR."
                )
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("فتح الإعدادات")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Theme.emerald, in: Capsule())
                }
            case .unavailable:
                cameraMessage(
                    symbol: "camera.metering.unknown",
                    title: "الكاميرا غير متاحة",
                    message: "لم يتم العثور على كاميرا على هذا الجهاز، لذلك تعذّر تشغيل الماسح."
                )
            }
        }
        .hissnCard()
    }

    private func cameraMessage(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42))
                .foregroundColor(Theme.warning)
            Text(title)
                .font(.headline)
                .foregroundColor(Theme.primaryText)
            Text(message)
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private func resultCard(_ content: String) -> some View {
        let analysis = QRAnalyzer.analyze(content)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: analysis.warnings.isEmpty ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.title2)
                    .foregroundColor(analysis.warnings.isEmpty ? Theme.emerald : Theme.warning)
                Text(analysis.warnings.isEmpty ? "لم تُرصد تحذيرات" : "انتبه قبل الفتح")
                    .font(.headline)
                    .foregroundColor(Theme.primaryText)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("المحتوى الكامل دون إخفاء")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.secondaryText)
                Text(content)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundColor(Theme.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            ForEach(analysis.warnings) { warning in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: warning.isDanger ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(warning.isDanger ? Theme.danger : Theme.warning)
                    Text(warning.text)
                        .font(.subheadline)
                        .foregroundColor(Theme.primaryText)
                    Spacer()
                }
            }

            if let seconds = clipboard.secondsRemaining {
                Text("نُسخ المحتوى، وسيُمسح من الحافظة بعد \(seconds) ثانية")
                    .font(.footnote)
                    .foregroundColor(Theme.cyan)
            }

            HStack(spacing: 12) {
                Button {
                    clipboard.copy(content)
                } label: {
                    Label("نسخ", systemImage: "doc.on.doc.fill")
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

                if let url = analysis.openableURL {
                    Button {
                        if analysis.warnings.isEmpty {
                            openURL(url)
                        } else {
                            confirmingOpen = true
                        }
                    } label: {
                        Label("فتح الرابط", systemImage: "safari.fill")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                analysis.warnings.isEmpty ? Theme.emerald : Theme.warning,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                }
            }

            Button {
                scannedContent = nil
                prepareCamera()
                Haptics.tap()
            } label: {
                Label("مسح رمز آخر", systemImage: "qrcode.viewfinder")
                    .font(.headline)
                    .foregroundColor(Theme.emerald)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
        }
        .hissnCard()
        .confirmationDialog(
            "فتح رابط فيه تحذيرات؟",
            isPresented: $confirmingOpen,
            titleVisibility: .visible
        ) {
            Button("فتح رغم التحذيرات", role: .destructive) {
                if let url = analysis.openableURL {
                    openURL(url)
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("راجع التحذيرات والمحتوى الكامل أعلاه قبل المتابعة.")
        }
    }

    private func prepareCamera() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            cameraState = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraState = .authorized
        case .notDetermined:
            cameraState = .checking
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    cameraState = granted ? .authorized : .denied
                }
            }
        case .denied, .restricted:
            cameraState = .denied
        @unknown default:
            cameraState = .denied
        }
    }
}

// MARK: - QR analysis

private struct QRWarning: Identifiable {
    let id = UUID()
    let text: String
    let isDanger: Bool
}

private struct QRAnalysis {
    let warnings: [QRWarning]
    let openableURL: URL?
}

private enum QRAnalyzer {
    private static let shorteners: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "rb.gy", "cutt.ly",
        "shorturl.at", "is.gd", "ow.ly", "buff.ly", "rebrand.ly", "s.id"
    ]

    static func analyze(_ rawContent: String) -> QRAnalysis {
        let content = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        var warnings: [QRWarning] = []

        if content.uppercased().hasPrefix("WIFI:") {
            warnings.append(QRWarning(
                text: "هذا رمز اتصال بشبكة Wi-Fi، وقد يحتوي اسم الشبكة وكلمة مرورها. لا تتصل بشبكات لا تعرف مصدرها.",
                isDanger: false
            ))
            return QRAnalysis(warnings: warnings, openableURL: nil)
        }

        guard let url = URL(string: content), let scheme = url.scheme?.lowercased() else {
            warnings.append(QRWarning(
                text: "المحتوى نص عادي وليس رابطًا، لذلك لا يوجد ما يمكن فتحه.",
                isDanger: false
            ))
            return QRAnalysis(warnings: warnings, openableURL: nil)
        }

        if scheme == "javascript" || scheme == "data" || scheme == "file" {
            warnings.append(QRWarning(
                text: "مخطط الرابط (\(scheme)) خطير ولا يجب فتحه من رمز QR.",
                isDanger: true
            ))
            return QRAnalysis(warnings: warnings, openableURL: nil)
        }

        guard scheme == "http" || scheme == "https" else {
            warnings.append(QRWarning(
                text: "هذا رابط من نوع \(scheme) وليس صفحة ويب، لذلك لن يفتحه حصن مباشرة.",
                isDanger: false
            ))
            return QRAnalysis(warnings: warnings, openableURL: nil)
        }

        if scheme == "http" {
            warnings.append(QRWarning(
                text: "الرابط يستخدم http غير المشفر، ويمكن اعتراض البيانات المرسلة عبره.",
                isDanger: true
            ))
        }

        if let host = url.host?.lowercased() {
            if isRawIPAddress(host) {
                warnings.append(QRWarning(
                    text: "الرابط يستخدم عنوان IP مباشرًا بدل اسم نطاق، وهي علامة شائعة في روابط التصيّد.",
                    isDanger: true
                ))
            }
            if shorteners.contains(host) {
                warnings.append(QRWarning(
                    text: "الرابط مختصر عبر \(host)، والوجهة الحقيقية مخفية حتى تفتحه.",
                    isDanger: false
                ))
            }
            if host.contains("xn--") {
                warnings.append(QRWarning(
                    text: "النطاق يستخدم ترميز Punycode (xn--)، وقد ينتحل اسم موقع معروف بأحرف مشابهة.",
                    isDanger: true
                ))
            }
            let labels = host.split(separator: ".")
            if labels.count >= 5 {
                warnings.append(QRWarning(
                    text: "النطاق فيه نطاقات فرعية كثيرة (\(labels.count))، وقد يُستخدم لإخفاء النطاق الحقيقي.",
                    isDanger: false
                ))
            }
        } else {
            warnings.append(QRWarning(
                text: "تعذّر تحديد نطاق الرابط، تعامل معه بحذر.",
                isDanger: true
            ))
        }

        if url.user != nil || authorityContainsAtSign(content) {
            warnings.append(QRWarning(
                text: "الرابط يحتوي علامة @ قبل النطاق، وقد يخدعك بشأن الموقع الحقيقي الذي ستزوره.",
                isDanger: true
            ))
        }

        return QRAnalysis(warnings: warnings, openableURL: url)
    }

    private static func isRawIPAddress(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            part.allSatisfy { $0.isNumber } && (Int(part).map { $0 <= 255 } ?? false)
        }
    }

    private static func authorityContainsAtSign(_ content: String) -> Bool {
        guard let schemeRange = content.range(of: "://") else { return false }
        let rest = content[schemeRange.upperBound...]
        let authority = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        return authority.contains("@")
    }
}

// MARK: - Camera representable

private struct QRScannerView: UIViewControllerRepresentable {
    let onResult: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let controller = QRScannerViewController()
        controller.onResult = onResult
        return controller
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {
        uiViewController.onResult = onResult
    }

    static func dismantleUIViewController(
        _ uiViewController: QRScannerViewController,
        coordinator: Void
    ) {
        uiViewController.stopSession()
    }
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onResult: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var didReportResult = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureSession()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startSession()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    func stopSession() {
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [session] in
                session.stopRunning()
            }
        }
    }

    private func startSession() {
        guard !session.isRunning, !didReportResult else { return }
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.startRunning()
        }
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        previewLayer = preview
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !didReportResult,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              object.type == .qr,
              let value = object.stringValue,
              !value.isEmpty else {
            return
        }
        didReportResult = true
        stopSession()
        onResult?(value)
    }
}

// MARK: - OpSec checklist

private struct ChecklistItem: Identifiable {
    let id: String
    let title: String
    let detail: String
}

private struct ChecklistCategory: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let items: [ChecklistItem]
}

private struct ChecklistSection: View {
    @AppStorage("appearanceMode") private var appearanceMode = "dark"
    @State private var checked: Set<String> = ChecklistSection.loadChecked()

    private static let defaultsKey = "hissn.checklist.checked.v1"

    private static let categories: [ChecklistCategory] = [
        ChecklistCategory(
            id: "accounts",
            title: "حماية الحسابات",
            symbol: "person.badge.shield.checkmark.fill",
            items: [
                ChecklistItem(id: "unique-passwords", title: "كلمة مرور فريدة لكل حساب", detail: "لا تعيد استخدام كلمة المرور نفسها في أكثر من خدمة."),
                ChecklistItem(id: "password-manager", title: "استخدام مدير كلمات مرور", detail: "خزّن كلمات المرور في مكان واحد مشفر بدل حفظها في الملاحظات."),
                ChecklistItem(id: "two-factor", title: "تفعيل التحقق بخطوتين", detail: "فضّل تطبيقات المصادقة أو مفاتيح الأمان على الرسائل النصية."),
                ChecklistItem(id: "recovery-codes", title: "حفظ أكواد الاسترداد بأمان", detail: "احتفظ بها في الخزنة المشفرة أو مطبوعة في مكان آمن."),
                ChecklistItem(id: "review-sessions", title: "مراجعة الجلسات النشطة", detail: "راجع الأجهزة المسجلة في حساباتك المهمة وسجّل خروج الغريب منها."),
                ChecklistItem(id: "login-alerts", title: "تفعيل تنبيهات تسجيل الدخول", detail: "ليصلك إشعار فوري عند أي دخول جديد لحساباتك.")
            ]
        ),
        ChecklistCategory(
            id: "device",
            title: "خصوصية الجهاز",
            symbol: "iphone.gen3",
            items: [
                ChecklistItem(id: "ios-updates", title: "تحديث iOS والتطبيقات", detail: "فعّل التحديثات التلقائية لسد الثغرات المعروفة."),
                ChecklistItem(id: "strong-passcode", title: "رمز قفل قوي مع Face ID", detail: "استخدم رمزًا طويلًا بدل أربعة أرقام متوقعة."),
                ChecklistItem(id: "auto-lock", title: "قفل تلقائي سريع", detail: "اجعل الجهاز يقفل بعد 30 ثانية أو دقيقة من عدم الاستخدام."),
                ChecklistItem(id: "notification-previews", title: "إخفاء معاينة الإشعارات", detail: "لا تعرض محتوى الرسائل على شاشة القفل."),
                ChecklistItem(id: "encrypted-backup", title: "نسخ احتياطي مشفر", detail: "فعّل التشفير للنسخ الاحتياطية على الحاسوب أو السحابة."),
                ChecklistItem(id: "app-permissions", title: "مراجعة أذونات التطبيقات", detail: "راجع أذونات الكاميرا والموقع والميكروفون دوريًا.")
            ]
        ),
        ChecklistCategory(
            id: "network",
            title: "أمن الشبكة",
            symbol: "wifi.shield.fill",
            items: [
                ChecklistItem(id: "public-wifi", title: "الحذر من الشبكات العامة", detail: "تجنب العمليات الحساسة على Wi-Fi عام أو استخدم VPN موثوقًا."),
                ChecklistItem(id: "encrypted-dns", title: "استخدام DNS مشفر", detail: "فعّل DNS over HTTPS/TLS حيثما أمكن."),
                ChecklistItem(id: "router-password", title: "تغيير كلمة مرور الراوتر", detail: "لا تترك كلمة المرور الافتراضية لواجهة إدارة الراوتر."),
                ChecklistItem(id: "wpa3", title: "تشفير WPA3 أو WPA2 قوي", detail: "استخدم كلمة مرور Wi-Fi طويلة وعشوائية."),
                ChecklistItem(id: "disable-wps", title: "إيقاف WPS", detail: "أغلق خاصية WPS في الراوتر لتقليل سطح الهجوم."),
                ChecklistItem(id: "iot-isolation", title: "عزل أجهزة إنترنت الأشياء", detail: "ضع الكاميرات والأجهزة الذكية على شبكة ضيوف منفصلة.")
            ]
        )
    ]

    private var totalCount: Int {
        Self.categories.reduce(0) { $0 + $1.items.count }
    }

    private var completedCount: Int {
        Self.categories.reduce(0) { sum, category in
            sum + category.items.filter { checked.contains($0.id) }.count
        }
    }

    private var fraction: Double {
        totalCount == 0 ? 0 : Double(completedCount) / Double(totalCount)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                progressCard

                ForEach(Self.categories) { category in
                    categoryCard(category)
                }

                appearanceCard
            }
            .padding(16)
        }
    }

    private var progressCard: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Theme.cardElevated, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(
                        LinearGradient(
                            colors: [Theme.emerald, Theme.cyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: fraction)
                Text("\(Int((fraction * 100).rounded()))٪")
                    .font(.headline.bold().monospacedDigit())
                    .foregroundColor(Theme.primaryText)
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                Text("مستوى حمايتك الشخصية")
                    .font(.headline)
                    .foregroundColor(Theme.primaryText)
                Text("أنجزت \(completedCount) من \(totalCount) خطوة")
                    .font(.subheadline)
                    .foregroundColor(Theme.secondaryText)
                Text(fraction >= 1
                     ? "ممتاز، أكملت كل الخطوات. راجعها دوريًا."
                     : "كل خطوة إضافية تقلل فرص اختراق حساباتك وأجهزتك.")
                    .font(.footnote)
                    .foregroundColor(Theme.secondaryText)
            }
            Spacer()
        }
        .hissnCard()
    }

    private func categoryCard(_ category: ChecklistCategory) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(category.title, systemImage: category.symbol)
                .font(.headline)
                .foregroundColor(Theme.primaryText)

            ForEach(category.items) { item in
                Toggle(isOn: binding(for: item.id)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.primaryText)
                        Text(item.detail)
                            .font(.footnote)
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                .tint(Theme.emerald)
            }
        }
        .hissnCard()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("المظهر", systemImage: "circle.lefthalf.filled")
                .font(.headline)
                .foregroundColor(Theme.primaryText)
            Picker("المظهر", selection: $appearanceMode) {
                Text("داكن").tag("dark")
                Text("حسب النظام").tag("system")
            }
            .pickerStyle(.segmented)
            .onChange(of: appearanceMode) { _ in Haptics.tap() }
            Text("الوضع الداكن هو الافتراضي، أو دع حصن يتبع مظهر جهازك.")
                .font(.footnote)
                .foregroundColor(Theme.secondaryText)
        }
        .hissnCard()
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { checked.contains(id) },
            set: { isOn in
                if isOn {
                    checked.insert(id)
                } else {
                    checked.remove(id)
                }
                Self.saveChecked(checked)
                Haptics.tap()
            }
        )
    }

    private static func loadChecked() -> Set<String> {
        let stored = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        return Set(stored)
    }

    private static func saveChecked(_ checked: Set<String>) {
        UserDefaults.standard.set(Array(checked), forKey: defaultsKey)
    }
}
