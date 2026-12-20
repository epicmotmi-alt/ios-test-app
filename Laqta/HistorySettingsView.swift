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
                settingsList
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

    private var settingsList: some View {
        List {
            HistorySectionView(
                entries: history.entries,
                onSelect: selectHistoryEntry,
                onDelete: { entry in history.remove(entry) },
                onClearAll: { confirmClearHistory = true }
            )
            DemoModeSectionView(settings: settings)
            APISettingsSectionView(
                settings: settings,
                visionKey: $visionKey,
                searchKey: $searchKey,
                keysSaved: $keysSaved
            )
            AppearanceSectionView(settings: settings)
            AboutSectionView()
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func selectHistoryEntry(_ entry: HistoryEntry) {
        Haptics.tap()
        session.start(image: nil, barcode: nil, textQuery: entry.query,
                      config: settings.makeConfig(), history: history)
        showResults = true
    }
}

// MARK: - History section

private struct HistorySectionView: View {
    let entries: [HistoryEntry]
    var onSelect: (HistoryEntry) -> Void
    var onDelete: (HistoryEntry) -> Void
    var onClearAll: () -> Void

    var body: some View {
        Section {
            if entries.isEmpty {
                emptyRow
            } else {
                entryRows
                clearButton
            }
        } header: {
            Text("سجل البحث")
        }
    }

    private var emptyRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundColor(Theme.secondaryText)
            Text("لا توجد عمليات بحث سابقة بعد. صوّر منتجًا وستظهر نتيجته هنا.")
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
        }
    }

    private var entryRows: some View {
        ForEach(entries) { entry in
            HistoryRowView(entry: entry) {
                onSelect(entry)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    onDelete(entry)
                } label: {
                    Label("حذف", systemImage: "trash")
                }
            }
        }
    }

    private var clearButton: some View {
        Button(role: .destructive) {
            onClearAll()
        } label: {
            Label("مسح السجل بالكامل", systemImage: "trash")
        }
    }
}

private struct HistoryRowView: View {
    let entry: HistoryEntry
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                HistoryThumbnailView(entry: entry)
                details
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.secondaryText)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            metaRow
        }
    }

    private var metaRow: some View {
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
}

private struct HistoryThumbnailView: View {
    let entry: HistoryEntry

    var body: some View {
        Group {
            if let data = entry.thumbnailData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Theme.brandGradient.opacity(0.85)
            Image(systemName: "camera.viewfinder")
                .foregroundColor(.white)
        }
    }
}

// MARK: - Demo mode section

private struct DemoModeSectionView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Section {
            Toggle(isOn: $settings.demoMode) {
                label
            }
            .tint(Theme.pink)
        } header: {
            Text("التجربة")
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("الوضع التجريبي", systemImage: "sparkles")
                .font(.body.weight(.semibold))
            Text("نتائج جاهزة من المتاجر الستة لتجربة التطبيق فورًا دون مفاتيح API.")
                .font(.caption)
                .foregroundColor(Theme.secondaryText)
        }
    }
}

// MARK: - API settings section

private struct APISettingsSectionView: View {
    @ObservedObject var settings: SettingsStore
    @Binding var visionKey: String
    @Binding var searchKey: String
    @Binding var keysSaved: Bool

    var body: some View {
        Section {
            visionProviderPicker
            visionModelRow
            APIKeyField(title: "مفتاح Vision API", key: $visionKey)
            searchProviderPicker
            APIKeyField(title: "مفتاح بحث الأسعار", key: $searchKey)
            saveButton
        } header: {
            Text("مفاتيح API")
        } footer: {
            Text("تُحفظ المفاتيح مشفرة في Keychain على جهازك فقط، ولا تُرسل إلا لمزود الخدمة الذي اخترته. أوقف الوضع التجريبي لاستخدام مفاتيحك الحقيقية.")
        }
    }

    private var visionProviderPicker: some View {
        Picker("مزود التعرف البصري", selection: $settings.visionProvider) {
            ForEach(VisionProvider.allCases) { provider in
                Text(provider.rawValue).tag(provider)
            }
        }
    }

    private var visionModelRow: some View {
        HStack {
            Label("النموذج", systemImage: "cpu")
            Spacer()
            TextField(settings.visionProvider.defaultModel, text: $settings.visionModel)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var searchProviderPicker: some View {
        Picker("مزود بحث الأسعار", selection: $settings.searchProvider) {
            ForEach(SearchProvider.allCases) { provider in
                Text(provider.rawValue).tag(provider)
            }
        }
    }

    private var saveButton: some View {
        Button {
            Keychain.save(visionKey, account: Keychain.visionKeyAccount)
            Keychain.save(searchKey, account: Keychain.searchKeyAccount)
            keysSaved = true
            Haptics.success()
        } label: {
            saveButtonLabel
        }
        .onChange(of: visionKey) { _ in keysSaved = false }
        .onChange(of: searchKey) { _ in keysSaved = false }
    }

    private var saveButtonLabel: some View {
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
}

private struct APIKeyField: View {
    let title: String
    @Binding var key: String

    var body: some View {
        SecureField(title, text: $key)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Appearance & about sections

private struct AppearanceSectionView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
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
}

private struct AboutSectionView: View {
    var body: some View {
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
