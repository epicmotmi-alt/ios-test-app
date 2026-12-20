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
                    if let outcome = session.outcome, outcome.cheapest != nil {
                        Button {
                            toggleSave(outcome: outcome)
                        } label: {
                            Image(systemName: saved.contains(query: outcome.query) ? "heart.fill" : "heart")
                                .foregroundColor(Theme.pink)
                        }
                    }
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
    private var content: some View {
        switch session.phase {
        case .idle, .loading:
            loadingView
        case .failed(let message):
            errorView(message: message)
        case .done:
            if let outcome = session.outcome {
                resultsView(outcome: outcome)
            } else {
                loadingView
            }
        }
    }

    // MARK: - Loading / error

    private var loadingView: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(settings.demoMode
                         ? "جارٍ تجهيز نتائج تجريبية من 6 متاجر…"
                         : "جارٍ التعرف على المنتج والبحث في 6 متاجر…")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .padding(.top, 8)
                ForEach(0..<5, id: \.self) { _ in SkeletonCard() }
            }
            .padding(16)
        }
    }

    private func errorView(message: String) -> some View {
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
            if !settings.demoMode {
                Text("يمكنك تفعيل الوضع التجريبي من تبويب «السجل والإعدادات» لتجربة التطبيق فورًا دون مفاتيح.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundColor(Theme.secondaryText)
                    .padding(.horizontal, 36)
            }
            Button("حسنًا") { dismiss() }
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal, 34)
                .padding(.vertical, 12)
                .background(Theme.brandGradient, in: Capsule())
        }
        .padding()
    }

    // MARK: - Results

    private func resultsView(outcome: SearchOutcome) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(outcome: outcome)
                if let savings = outcome.savings, let cheapest = outcome.cheapest {
                    savingsBanner(savings: savings, store: cheapest.store)
                }
                filterBar
                sortBar
                listingCards(outcome: outcome)
                fallbackCards(outcome: outcome)
            }
            .padding(16)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: filter)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: sort)
        }
    }

    private func header(outcome: SearchOutcome) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(outcome.detected.displayTitle)
                        .font(.title3.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    if !outcome.detected.nameEN.isEmpty,
                       outcome.detected.nameEN != outcome.detected.displayTitle {
                        Text(outcome.detected.nameEN)
                            .font(.subheadline)
                            .foregroundColor(Theme.secondaryText)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                Spacer()
                if outcome.isDemo { DemoBadge() }
            }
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
            if outcome.isBarcode {
                Label("تم البحث برقم الباركود لمطابقة دقيقة", systemImage: "barcode.viewfinder")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.green)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .laqtaCard()
    }

    private func savingsBanner(savings: Double, store: Store) -> some View {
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
        .background(
            LinearGradient(colors: [Theme.green, Color(red: 0.02, green: 0.62, blue: 0.45)],
                           startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "الكل", store: nil)
                ForEach(Store.priority) { store in
                    filterChip(title: store.arabicName, store: store)
                }
            }
        }
    }

    private func filterChip(title: String, store: Store?) -> some View {
        let selected = filter == store
        return Button {
            Haptics.selection()
            filter = store
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(selected ? .white : .primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(selected ? AnyShapeStyle(Theme.brandGradient)
                                     : AnyShapeStyle(Theme.card),
                            in: Capsule())
                .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: selected ? 0 : 1))
        }
    }

    private var sortBar: some View {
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
        } else {
            ForEach(listings) { listing in
                listingCard(listing: listing, outcome: outcome)
            }
        }
    }

    private func listingCard(listing: ProductListing, outcome: SearchOutcome) -> some View {
        let isCheapest = outcome.cheapest?.id == listing.id && outcome.pricedListings.count > 1
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ProductThumbnail(urlString: listing.thumbnailURL)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        StoreBadge(store: listing.store)
                        if listing.store.isLocal {
                            Label("توصيل محلي", systemImage: "truck.box.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(Theme.green)
                        }
                        Spacer()
                        if isCheapest {
                            Text("أقل سعر")
                                .font(.caption.weight(.heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Theme.green, in: Capsule())
                        }
                    }
                    Text(listing.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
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
            }
            HStack(alignment: .center) {
                if let price = listing.priceSAR {
                    Text(PriceFormat.sar(price))
                        .font(.title3.bold())
                        .foregroundColor(isCheapest ? Theme.green : .primary)
                } else {
                    Text("تحقق من السعر في المتجر")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer()
                Button {
                    saveListing(listing: listing, outcome: outcome)
                } label: {
                    Image(systemName: "heart")
                        .foregroundColor(Theme.pink)
                        .frame(width: 42, height: 42)
                        .background(Theme.pink.opacity(0.10), in: Circle())
                }
                Button {
                    open(link: listing.link)
                } label: {
                    HStack(spacing: 6) {
                        Text("فتح في المتجر")
                        Image(systemName: "arrow.up.left.square.fill")
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(isCheapest ? AnyShapeStyle(Theme.green)
                                           : AnyShapeStyle(Theme.brandGradient),
                                in: Capsule())
                }
            }
        }
        .padding(14)
        .laqtaCard()
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isCheapest ? Theme.green : Color.clear, lineWidth: 2)
        )
    }

    @ViewBuilder
    private func fallbackCards(outcome: SearchOutcome) -> some View {
        var missing = outcome.missingStores
        if let filter {
            missing = missing.filter { $0 == filter }
        }
        if !missing.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("ابحث مباشرة في بقية المتاجر")
                    .font(.headline)
                Text("لم تصلنا أسعار مؤكدة من هذه المتاجر، لكن الرابط يفتح بحثًا جاهزًا بالمنتج نفسه.")
                    .font(.caption)
                    .foregroundColor(Theme.secondaryText)
                ForEach(missing) { store in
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
                    .onTapGesture {
                        open(link: DeepLinks.searchURL(store: store, query: outcome.query))
                    }
                }
            }
            .padding(.top, 6)
        }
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
