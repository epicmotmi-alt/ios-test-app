import SwiftUI

struct HistorySettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var saved: SavedStore
    @EnvironmentObject private var history: HistoryStore

    @StateObject private var session = SearchSession()
    @State private var showResults = false
    @State private var visionKey = ""
    @State private var searchKey = ""
    @State private var keysSaved = false
    @State private var confirmClearHistory = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                List {
                    historySection
                    demoSection
                    apiSection
                    appearanceSection
                    aboutSection
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("السجل والإعدادات")
            .sheet(isPresented: $showResults) {
                ResultsView(session: session)
                    .environmentObject(settings)
                    .environmentObject(saved)
                    .environmentObject(history)
            }
            .confirmationDialog("مسح سجل البحث بالكامل؟",
                                isPresented: $confirmClearHistory,
                                titleVisibility: .visible) {
                Button("مسح السجل", role: .destructive) { history.clearAll() }
                Button("إلغاء", role: .cancel) {}
            }
            .onAppear {
                visionKey = Keychain.load(account: Keychain.visionKeyAccount) ?? ""
                searchKey = Keychain.load(account: Keychain.searchKeyAccount) ?? ""
            }
        }
    }

    // MARK: - History

    private var historySection: some View {
        Section {
            if history.entries.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundColor(Theme.secondaryText)
                    Text("لا توجد عمليات بحث سابقة بعد. صوّر منتجًا وستظهر نتيجته هنا.")
                        .font(.subheadline)
                        .foregroundColor(Theme.secondaryText)
                }
            } else {
                ForEach(history.entries) { entry in
                    historyRow(entry: entry)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                history.remove(entry)
                            } label: {
                                Label("حذف", systemImage: "trash")
                            }
                        }
                }
                Button(role: .destructive) {
                    confirmClearHistory = true
                } label: {
                    Label("مسح السجل بالكامل", systemImage: "trash")
                }
            }
        } header: {
            Text("سجل البحث")
        }
    }

    private func historyRow(entry: HistoryEntry) -> some View {
        Button {
            Haptics.tap()
            session.start(image: nil, barcode: nil, textQuery: entry.query,
                          config: settings.makeConfig(), history: history)
            showResults = true
        } label: {
            HStack(spacing: 12) {
                historyThumbnail(entry: entry)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 8) {
                        if let price = entry.lowestPriceSAR {
                            Text(PriceFormat.sar(price))
                                .font(.caption.weight(.bold))
                                .foregroundColor(Theme.green)
                        }
                        if let store = entry.store {
                            StoreBadge(store: store)
                        }
                        Text(entry.date, style: .date)
                            .font(.caption2)
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func historyThumbnail(entry: HistoryEntry) -> some View {
        if let data = entry.thumbnailData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            ZStack {
                Theme.brandGradient.opacity(0.85)
                Image(systemName: "camera.viewfinder")
                    .foregroundColor(.white)
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Demo mode

    private var demoSection: some View {
        Section {
            Toggle(isOn: $settings.demoMode) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("الوضع التجريبي", systemImage: "sparkles")
                        .font(.body.weight(.semibold))
                    Text("نتائج جاهزة من المتاجر الستة لتجربة التطبيق فورًا دون مفاتيح API.")
                        .font(.caption)
                        .foregroundColor(Theme.secondaryText)
                }
            }
            .tint(Theme.pink)
        } header: {
            Text("التجربة")
        }
    }

    // MARK: - API settings

    private var apiSection: some View {
        Section {
            Picker("مزود التعرف البصري", selection: $settings.visionProvider) {
                ForEach(VisionProvider.allCases) { provider in
                    Text(provider.rawValue).tag(provider)
                }
            }
            HStack {
                Label("النموذج", systemImage: "cpu")
                Spacer()
                TextField(settings.visionProvider.defaultModel, text: $settings.visionModel)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
            }
            SecureField("مفتاح Vision API", text: $visionKey)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)

            Picker("مزود بحث الأسعار", selection: $settings.searchProvider) {
                ForEach(SearchProvider.allCases) { provider in
                    Text(provider.rawValue).tag(provider)
                }
            }
            SecureField("مفتاح بحث الأسعار", text: $searchKey)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)

            Button {
                Keychain.save(visionKey, account: Keychain.visionKeyAccount)
                Keychain.save(searchKey, account: Keychain.searchKeyAccount)
                keysSaved = true
                Haptics.success()
            } label: {
                HStack {
                    Label("حفظ المفاتيح في Keychain", systemImage: "lock.shield.fill")
                        .font(.body.weight(.semibold))
                    Spacer()
                    if keysSaved {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(Theme.green)
                    }
                }
            }
            .onChange(of: visionKey) { _ in keysSaved = false }
            .onChange(of: searchKey) { _ in keysSaved = false }
        } header: {
            Text("مفاتيح API")
        } footer: {
            Text("تُحفظ المفاتيح مشفرة في Keychain على جهازك فقط، ولا تُرسل إلا لمزود الخدمة الذي اخترته. أوقف الوضع التجريبي لاستخدام مفاتيحك الحقيقية.")
        }
    }

    // MARK: - Appearance & about

    private var appearanceSection: some View {
        Section {
            Picker("المظهر", selection: $settings.appearance) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("المظهر")
        }
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Label("لقطة", systemImage: "camera.viewfinder")
                Spacer()
                Text("الإصدار 1.0")
                    .foregroundColor(Theme.secondaryText)
            }
            Text("يقارن الأسعار بين أمازون السعودية، نون، شي إن، علي إكسبريس، ترنديول، وتيمو، مع تحويل العملات إلى الريال السعودي.")
                .font(.caption)
                .foregroundColor(Theme.secondaryText)
        } header: {
            Text("عن التطبيق")
        }
    }
}
