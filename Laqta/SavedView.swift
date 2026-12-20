import SwiftUI

struct SavedView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var saved: SavedStore

    @State private var refreshingIDs: Set<UUID> = []
    /// Price change after the last refresh, keyed by saved item id.
    @State private var deltas: [UUID: Double] = [:]
    @State private var refreshError: String?
    @State private var safariItem: SavedSafariItem?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                if saved.items.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(saved.items) { item in
                            savedCard(item: item)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        saved.remove(item)
                                    } label: {
                                        Label("حذف", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("المحفوظات")
            .sheet(item: $safariItem) { item in
                SafariSheet(url: item.url).ignoresSafeArea()
            }
            .alert("تعذر تحديث الأسعار", isPresented: Binding(
                get: { refreshError != nil },
                set: { if !$0 { refreshError = nil } }
            )) {
                Button("حسنًا", role: .cancel) { refreshError = nil }
            } message: {
                Text(refreshError ?? "")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 54))
                .foregroundStyle(Theme.brandGradient)
            Text("لا توجد منتجات محفوظة بعد")
                .font(.title3.bold())
            Text("ابحث عن منتج بالكاميرا ثم اضغط قلب الحفظ، وستجده هنا مع أقل سعر وجدناه لتتبّع تغيّره.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.secondaryText)
                .padding(.horizontal, 36)
        }
        .padding()
    }

    private func savedCard(item: SavedProduct) -> some View {
        SavedCardView(
            item: item,
            isRefreshing: refreshingIDs.contains(item.id),
            delta: deltas[item.id],
            onRefresh: { refresh(item: item) },
            onOpen: { openStore(item: item) }
        )
    }

    private func openStore(item: SavedProduct) {
        if let url = URL(string: item.link) {
            Haptics.tap()
            safariItem = SavedSafariItem(url: url)
        }
    }

    private func refresh(item: SavedProduct) {
        guard !refreshingIDs.contains(item.id) else { return }
        refreshingIDs.insert(item.id)
        // Capture plain values, not the whole model, into the task.
        let itemID = item.id
        let query = item.query
        let oldPrice = item.lowestPriceSAR
        let config = settings.makeConfig()
        let seed = Int(Date().timeIntervalSince1970 / 60)
        Task {
            do {
                let listings = try await SearchEngine.refreshListings(
                    query: query, config: config, seed: seed)
                let cheapest = listings
                    .filter { $0.priceSAR != nil }
                    .min { ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity) }
                await MainActor.run {
                    refreshingIDs.remove(itemID)
                    if let cheapest {
                        saved.updatePrice(id: itemID, price: cheapest.priceSAR,
                                          store: cheapest.store, link: cheapest.link)
                        if let oldPrice, let newPrice = cheapest.priceSAR {
                            deltas[itemID] = newPrice - oldPrice
                        }
                        Haptics.success()
                    } else {
                        refreshError = "لم نجد أسعارًا جديدة لهذا المنتج حاليًا."
                    }
                }
            } catch {
                await MainActor.run {
                    refreshingIDs.remove(itemID)
                    refreshError = error.localizedDescription
                    Haptics.warning()
                }
            }
        }
    }
}

private struct SavedSafariItem: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Saved card components

private struct SavedCardView: View {
    let item: SavedProduct
    let isRefreshing: Bool
    let delta: Double?
    var onRefresh: () -> Void
    var onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topRow
            actionRow
        }
        .padding(14)
        .laqtaCard()
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: 12) {
            ProductThumbnail(urlString: item.thumbnailURL, size: 72)
            details
            Spacer()
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StoreBadge(store: item.store)
                Text(item.savedAt, style: .date)
                    .font(.caption2)
                    .foregroundColor(Theme.secondaryText)
            }
            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            priceText
            if let delta {
                DeltaBadgeView(delta: delta)
            }
        }
    }

    @ViewBuilder
    private var priceText: some View {
        if let price = item.lowestPriceSAR {
            Text(PriceFormat.sar(price))
                .font(.title3.bold())
                .foregroundColor(Theme.green)
        } else {
            Text("السعر غير معروف")
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            refreshButton
            openButton
        }
    }

    private var refreshButton: some View {
        Button(action: onRefresh) {
            HStack(spacing: 6) {
                if isRefreshing {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
                Text("تحديث الأسعار")
            }
            .font(.subheadline.weight(.bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Theme.brandGradient, in: Capsule())
        }
        .disabled(isRefreshing)
    }

    private var openButton: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Text("فتح في المتجر")
                Image(systemName: "arrow.up.left.square.fill")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundColor(Theme.violet)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Theme.violet.opacity(0.10), in: Capsule())
        }
    }
}

private struct DeltaBadgeView: View {
    let delta: Double

    var body: some View {
        if abs(delta) < 0.5 {
            Label("السعر ثابت منذ آخر تحديث", systemImage: "equal.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
        } else if delta < 0 {
            Label("انخفض \(PriceFormat.sar(abs(delta)))", systemImage: "arrow.down.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundColor(Theme.green)
        } else {
            Label("ارتفع \(PriceFormat.sar(delta))", systemImage: "arrow.up.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundColor(Theme.red)
        }
    }
}
