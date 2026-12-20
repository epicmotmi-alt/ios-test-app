import SafariServices
import SwiftUI

struct SafariSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

private struct SafariItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ResultsView: View {
    @ObservedObject var session: SearchSession
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var saved: SavedStore
    @Environment(\.dismiss) private var dismiss

    @State private var filter: Store? = nil
    @State private var sort: SortOption = .lowestPrice
    @State private var safariItem: SafariItem?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                content
            }
            .navigationTitle("نتائج المقارنة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    saveToolbarButton
                }
            }
            .sheet(item: $safariItem) { item in
                SafariSheet(url: item.url)
                    .ignoresSafeArea()
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder
    private var saveToolbarButton: some View {
        if let outcome = session.outcome, outcome.cheapest != nil {
            Button {
                toggleSave(outcome: outcome)
            } label: {
                Image(systemName: saved.contains(query: outcome.query) ? "heart.fill" : "heart")
                    .foregroundColor(Theme.pink)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle, .loading:
            ResultsLoadingView(demoMode: settings.demoMode)
        case .failed(let message):
            ResultsErrorView(message: message, demoMode: settings.demoMode) {
                dismiss()
            }
        case .done:
            if let outcome = session.outcome {
                resultsView(outcome: outcome)
            } else {
                ResultsLoadingView(demoMode: settings.demoMode)
            }
        }
    }

    // MARK: - Results

    private func resultsView(outcome: SearchOutcome) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ResultsHeaderView(outcome: outcome)
                savingsBanner(outcome: outcome)
                FilterBarView(filter: $filter)
                SortBarView(sort: $sort)
                listingCards(outcome: outcome)
                fallbackCards(outcome: outcome)
            }
            .padding(16)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: filter)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: sort)
        }
    }

    @ViewBuilder
    private func savingsBanner(outcome: SearchOutcome) -> some View {
        if let savings = outcome.savings, let cheapest = outcome.cheapest {
            SavingsBannerView(savings: savings, store: cheapest.store)
        }
    }

    private func sortedListings(outcome: SearchOutcome) -> [ProductListing] {
        var listings = outcome.listings
        if let filter {
            listings = listings.filter { $0.store == filter }
        }
        switch sort {
        case .lowestPrice:
            listings.sort { ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity) }
        case .bestMatch:
            listings.sort {
                if $0.matchScore != $1.matchScore { return $0.matchScore > $1.matchScore }
                return ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity)
            }
        case .localFast:
            listings.sort {
                if $0.store.isLocal != $1.store.isLocal { return $0.store.isLocal }
                return ($0.priceSAR ?? .infinity) < ($1.priceSAR ?? .infinity)
            }
        }
        return listings
    }

    @ViewBuilder
    private func listingCards(outcome: SearchOutcome) -> some View {
        let listings = sortedListings(outcome: outcome)
        if listings.isEmpty {
            EmptyListingsView()
        } else {
            ForEach(listings) { listing in
                ListingCardView(
                    listing: listing,
                    isCheapest: isCheapest(listing: listing, outcome: outcome),
                    onSave: { saveListing(listing: listing, outcome: outcome) },
                    onOpen: { open(link: listing.link) }
                )
            }
        }
    }

    private func isCheapest(listing: ProductListing, outcome: SearchOutcome) -> Bool {
        outcome.cheapest?.id == listing.id && outcome.pricedListings.count > 1
    }

    @ViewBuilder
    private func fallbackCards(outcome: SearchOutcome) -> some View {
        let missing = missingStores(outcome: outcome)
        if !missing.isEmpty {
            FallbackSectionView(stores: missing, query: outcome.query) { store in
                open(link: DeepLinks.searchURL(store: store, query: outcome.query))
            }
        }
    }

    private func missingStores(outcome: SearchOutcome) -> [Store] {
        var missing = outcome.missingStores
        if let filter {
            missing = missing.filter { $0 == filter }
        }
        return missing
    }

    // MARK: - Actions

    private func open(link: String) {
        guard let url = URL(string: link) else { return }
        Haptics.tap()
        safariItem = SafariItem(url: url)
    }

    private func toggleSave(outcome: SearchOutcome) {
        if saved.contains(query: outcome.query) {
            if let existing = saved.items.first(where: {
                $0.query.lowercased() == outcome.query.lowercased()
            }) {
                saved.remove(existing)
            }
        } else if let cheapest = outcome.cheapest {
            saved.add(SavedProduct(
                id: UUID(), title: outcome.detected.displayTitle, query: outcome.query,
                lowestPriceSAR: cheapest.priceSAR, storeRaw: cheapest.store.rawValue,
                link: cheapest.link, thumbnailURL: cheapest.thumbnailURL, savedAt: Date()
            ))
            Haptics.success()
        }
    }

    private func saveListing(listing: ProductListing, outcome: SearchOutcome) {
        saved.add(SavedProduct(
            id: UUID(), title: outcome.detected.displayTitle, query: outcome.query,
            lowestPriceSAR: listing.priceSAR, storeRaw: listing.store.rawValue,
            link: listing.link, thumbnailURL: listing.thumbnailURL, savedAt: Date()
        ))
        Haptics.success()
    }
}

// MARK: - Loading / error states

private struct ResultsLoadingView: View {
    let demoMode: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                statusRow
                ForEach(0..<5, id: \.self) { _ in SkeletonCard() }
            }
            .padding(16)
        }
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(demoMode
                 ? "جارٍ تجهيز نتائج تجريبية من 6 متاجر…"
                 : "جارٍ التعرف على المنتج والبحث في 6 متاجر…")
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding(.top, 8)
    }
}

private struct ResultsErrorView: View {
    let message: String
    let demoMode: Bool
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(Theme.orange)
            Text("تعذر إتمام البحث")
                .font(.title3.bold())
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.secondaryText)
                .padding(.horizontal, 28)
            if !demoMode {
                Text("يمكنك تفعيل الوضع التجريبي من تبويب «السجل والإعدادات» لتجربة التطبيق فورًا دون مفاتيح.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundColor(Theme.secondaryText)
                    .padding(.horizontal, 36)
            }
            closeButton
        }
        .padding()
    }

    private var closeButton: some View {
        Button("حسنًا", action: onClose)
            .font(.headline)
            .foregroundColor(.white)
            .padding(.horizontal, 34)
            .padding(.vertical, 12)
            .background(Theme.brandGradient, in: Capsule())
    }
}

// MARK: - Header

private struct ResultsHeaderView: View {
    let outcome: SearchOutcome

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            titleRow
            tagsRow
            if outcome.isBarcode {
                barcodeNote
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .laqtaCard()
    }

    private var titleRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(outcome.detected.displayTitle)
                    .font(.title3.bold())
                    .fixedSize(horizontal: false, vertical: true)
                englishName
            }
            Spacer()
            if outcome.isDemo { DemoBadge() }
        }
    }

    @ViewBuilder
    private var englishName: some View {
        let nameEN = outcome.detected.nameEN
        if !nameEN.isEmpty, nameEN != outcome.detected.displayTitle {
            Text(nameEN)
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var tagsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !outcome.detected.brand.isEmpty {
                    TagChip(text: outcome.detected.brand, icon: "tag.fill")
                }
                if !outcome.detected.model.isEmpty {
                    TagChip(text: outcome.detected.model, icon: "barcode")
                }
                if !outcome.detected.category.isEmpty {
                    TagChip(text: outcome.detected.category, icon: "square.grid.2x2.fill")
                }
                if outcome.detected.confidence > 0 {
                    TagChip(text: "ثقة التعرف \(Int(outcome.detected.confidence * 100))٪",
                            icon: "checkmark.seal.fill")
                }
                ForEach(outcome.detected.attributes, id: \.self) { attribute in
                    TagChip(text: attribute)
                }
            }
        }
    }

    private var barcodeNote: some View {
        Label("تم البحث برقم الباركود لمطابقة دقيقة", systemImage: "barcode.viewfinder")
            .font(.caption.weight(.semibold))
            .foregroundColor(Theme.green)
    }
}

// MARK: - Savings banner

private struct SavingsBannerView: View {
    let savings: Double
    let store: Store

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "piggybank.fill")
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("توفير \(PriceFormat.sar(savings))")
                    .font(.headline)
                Text("عند الشراء من \(store.arabicName) مقارنة بأعلى سعر وجدناه")
                    .font(.caption)
                    .opacity(0.9)
            }
            Spacer()
        }
        .foregroundColor(.white)
        .padding(14)
        .background(bannerBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var bannerBackground: LinearGradient {
        LinearGradient(colors: [Theme.green, Color(red: 0.02, green: 0.62, blue: 0.45)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

// MARK: - Filter / sort bars

private struct FilterBarView: View {
    @Binding var filter: Store?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChipView(title: "الكل", selected: filter == nil) {
                    select(nil)
                }
                ForEach(Store.priority) { store in
                    FilterChipView(title: store.arabicName, selected: filter == store) {
                        select(store)
                    }
                }
            }
        }
    }

    private func select(_ store: Store?) {
        Haptics.selection()
        filter = store
    }
}

private struct FilterChipView: View {
    let title: String
    let selected: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            label
        }
    }

    @ViewBuilder
    private var label: some View {
        let text = Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundColor(selected ? .white : .primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        if selected {
            text.background(Theme.brandGradient, in: Capsule())
        } else {
            text
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: 1))
        }
    }
}

private struct SortBarView: View {
    @Binding var sort: SortOption

    var body: some View {
        HStack {
            Label("الترتيب", systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
            Spacer()
            Picker("الترتيب", selection: $sort) {
                ForEach(SortOption.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.violet)
        }
    }
}

// MARK: - Listing cards

private struct EmptyListingsView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundColor(Theme.secondaryText)
            Text("لا توجد نتائج مسعّرة لهذا الاختيار، جرّب روابط البحث المباشرة بالأسفل.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }
}

private struct ListingCardView: View {
    let listing: ProductListing
    let isCheapest: Bool
    var onSave: () -> Void
    var onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topRow
            priceRow
        }
        .padding(14)
        .laqtaCard()
        .overlay(borderOverlay)
    }

    private var borderOverlay: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(isCheapest ? Theme.green : Color.clear, lineWidth: 2)
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: 12) {
            ProductThumbnail(urlString: listing.thumbnailURL)
            details
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            badgeRow
            Text(listing.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            ratingRow
        }
    }

    private var badgeRow: some View {
        HStack(spacing: 8) {
            StoreBadge(store: listing.store)
            if listing.store.isLocal {
                Label("توصيل محلي", systemImage: "truck.box.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(Theme.green)
            }
            Spacer()
            if isCheapest {
                cheapestBadge
            }
        }
    }

    private var cheapestBadge: some View {
        Text("أقل سعر")
            .font(.caption.weight(.heavy))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Theme.green, in: Capsule())
    }

    @ViewBuilder
    private var ratingRow: some View {
        if let rating = listing.rating, rating > 0 {
            HStack(spacing: 6) {
                StarsView(rating: rating)
                if let count = listing.reviewCount, count > 0 {
                    Text("(\(count))")
                        .font(.caption2)
                        .foregroundColor(Theme.secondaryText)
                }
            }
        }
    }

    private var priceRow: some View {
        HStack(alignment: .center) {
            priceText
            Spacer()
            saveButton
            openButton
        }
    }

    @ViewBuilder
    private var priceText: some View {
        if let price = listing.priceSAR {
            Text(PriceFormat.sar(price))
                .font(.title3.bold())
                .foregroundColor(isCheapest ? Theme.green : .primary)
        } else {
            Text("تحقق من السعر في المتجر")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
        }
    }

    private var saveButton: some View {
        Button(action: onSave) {
            Image(systemName: "heart")
                .foregroundColor(Theme.pink)
                .frame(width: 42, height: 42)
                .background(Theme.pink.opacity(0.10), in: Circle())
        }
    }

    private var openButton: some View {
        Button(action: onOpen) {
            openButtonLabel
        }
    }

    @ViewBuilder
    private var openButtonLabel: some View {
        let label = HStack(spacing: 6) {
            Text("فتح في المتجر")
            Image(systemName: "arrow.up.left.square.fill")
        }
        .font(.subheadline.weight(.bold))
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        if isCheapest {
            label.background(Theme.green, in: Capsule())
        } else {
            label.background(Theme.brandGradient, in: Capsule())
        }
    }
}

// MARK: - Fallback deep-link cards

private struct FallbackSectionView: View {
    let stores: [Store]
    let query: String
    var onOpenStore: (Store) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ابحث مباشرة في بقية المتاجر")
                .font(.headline)
            Text("لم تصلنا أسعار مؤكدة من هذه المتاجر، لكن الرابط يفتح بحثًا جاهزًا بالمنتج نفسه.")
                .font(.caption)
                .foregroundColor(Theme.secondaryText)
            ForEach(stores) { store in
                FallbackCardView(store: store) {
                    onOpenStore(store)
                }
            }
        }
        .padding(.top, 6)
    }
}

private struct FallbackCardView: View {
    let store: Store
    var onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            StoreBadge(store: store)
            Text("بحث في \(store.arabicName)")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Image(systemName: "arrow.up.left.square")
                .foregroundColor(Theme.violet)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .laqtaCard()
        .onTapGesture(perform: onTap)
    }
}
