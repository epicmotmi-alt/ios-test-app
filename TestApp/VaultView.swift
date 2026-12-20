import SwiftUI

struct VaultView: View {
    @ObservedObject var store: VaultStore
    @StateObject private var clipboard = SecureClipboard()

    @State private var search = ""
    @State private var selectedCategory: VaultCategory?
    @State private var editorPresentation: EditorPresentation?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.background.ignoresSafeArea()

                if store.isUnlocked {
                    unlockedContent
                } else {
                    lockedContent
                }

                if let seconds = clipboard.secondsRemaining {
                    clipboardToast(seconds: seconds)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: clipboard.secondsRemaining)
            .navigationTitle("الخزنة المشفرة")
            .toolbar {
                if store.isUnlocked {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            editorPresentation = EditorPresentation(item: nil)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(Theme.emerald)
                        }
                        .accessibilityLabel("إضافة عنصر")
                    }
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            store.lock()
                            Haptics.tap()
                        } label: {
                            Image(systemName: "lock.fill")
                                .foregroundColor(Theme.secondaryText)
                        }
                        .accessibilityLabel("قفل الخزنة")
                    }
                }
            }
            .sheet(item: $editorPresentation) { presentation in
                VaultItemEditor(store: store, clipboard: clipboard, item: presentation.item)
            }
        }
    }

    // MARK: - Locked

    private var lockedContent: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.card)
                    .frame(width: 128, height: 128)
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.emerald, Theme.cyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            VStack(spacing: 8) {
                Text("الخزنة مقفلة")
                    .font(.title2.bold())
                    .foregroundColor(Theme.primaryText)
                Text("بياناتك مشفرة محليًا بـ AES-GCM ولا تغادر جهازك أبدًا.")
                    .font(.subheadline)
                    .foregroundColor(Theme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            if let error = store.authError {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(Theme.danger)
                    .multilineTextAlignment(.center)
            }
            Button {
                store.authenticate()
            } label: {
                Label("فتح بـ Face ID", systemImage: "faceid")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(Theme.emerald, in: Capsule())
            }
            Spacer()
        }
        .padding(28)
    }

    // MARK: - Unlocked

    private var unlockedContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let warning = store.lockWarning {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(Theme.warning)
                        Text(warning)
                            .font(.footnote)
                            .foregroundColor(Theme.primaryText)
                        Spacer()
                    }
                    .hissnCard()
                }

                searchField
                categoryChips

                let results = store.filtered(search: search, category: selectedCategory)
                if results.isEmpty {
                    emptyState
                } else {
                    ForEach(results) { item in
                        VaultItemRow(item: item, clipboard: clipboard) {
                            editorPresentation = EditorPresentation(item: item)
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, clipboard.secondsRemaining == nil ? 0 : 72)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Theme.secondaryText)
            TextField("ابحث في الخزنة", text: $search)
                .autocorrectionDisabled(true)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.secondaryText)
                }
                .accessibilityLabel("مسح البحث")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "الكل", symbol: "square.grid.2x2.fill", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(VaultCategory.allCases) { category in
                    chip(
                        title: category.title,
                        symbol: category.symbol,
                        isSelected: selectedCategory == category
                    ) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(title: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tap()
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(isSelected ? .white : Theme.secondaryText)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    isSelected ? Theme.emerald : Theme.card,
                    in: Capsule()
                )
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: isSelected ? 0 : 1))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray.fill")
                .font(.system(size: 40))
                .foregroundColor(Theme.secondaryText)
            Text(store.items.isEmpty ? "خزنتك فارغة" : "لا توجد نتائج مطابقة")
                .font(.headline)
                .foregroundColor(Theme.primaryText)
            Text(store.items.isEmpty
                 ? "أضف أول تسجيل دخول أو كود استرداد أو ملاحظة آمنة."
                 : "جرّب كلمة بحث أو تصنيفًا مختلفًا.")
                .font(.subheadline)
                .foregroundColor(Theme.secondaryText)
                .multilineTextAlignment(.center)
            if store.items.isEmpty {
                Button {
                    editorPresentation = EditorPresentation(item: nil)
                } label: {
                    Label("إضافة عنصر", systemImage: "plus")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(Theme.emerald, in: Capsule())
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .hissnCard()
    }

    private func clipboardToast(seconds: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.on.clipboard.fill")
                .foregroundColor(Theme.emerald)
            VStack(alignment: .leading, spacing: 2) {
                Text("نُسخ السر بأمان")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.primaryText)
                Text("سيُمسح من الحافظة بعد \(seconds) ثانية")
                    .font(.footnote)
                    .foregroundColor(Theme.secondaryText)
            }
            Spacer()
            Text("\(seconds)")
                .font(.title3.bold().monospacedDigit())
                .foregroundColor(Theme.cyan)
            Button {
                clipboard.clearIfNeeded()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(Theme.secondaryText)
            }
            .accessibilityLabel("مسح الحافظة الآن")
        }
        .hissnCard()
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

private struct EditorPresentation: Identifiable {
    let id = UUID()
    let item: VaultItem?
}

private struct VaultItemRow: View {
    let item: VaultItem
    let clipboard: SecureClipboard
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Theme.cardElevated)
                            .frame(width: 46, height: 46)
                        Image(systemName: item.category.symbol)
                            .foregroundColor(Theme.cyan)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.headline)
                            .foregroundColor(Theme.primaryText)
                            .lineLimit(1)
                        Text(item.username.isEmpty ? item.category.title : item.username)
                            .font(.subheadline)
                            .foregroundColor(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            CopyButton(value: item.secret, clipboard: clipboard)
                .font(.title3)

            Image(systemName: "chevron.left")
                .font(.footnote.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
        }
        .hissnCard()
    }
}

private struct VaultItemEditor: View {
    @ObservedObject var store: VaultStore
    let clipboard: SecureClipboard
    let item: VaultItem?

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var username = ""
    @State private var secret = ""
    @State private var notes = ""
    @State private var category: VaultCategory = .login
    @State private var confirmingDelete = false

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !secret.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("التصنيف")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(Theme.secondaryText)
                            Picker("التصنيف", selection: $category) {
                                ForEach(VaultCategory.allCases) { category in
                                    Label(category.title, systemImage: category.symbol)
                                        .tag(category)
                                }
                            }
                            .pickerStyle(.menu)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Theme.stroke, lineWidth: 1)
                            )
                        }

                        HissnTextField(title: "العنوان", text: $title, placeholder: "مثال: حساب البنك")
                        HissnTextField(title: "اسم المستخدم / الحساب", text: $username, placeholder: "اختياري")
                        HissnTextField(title: "السر", text: $secret, placeholder: "كلمة المرور أو الكود أو المفتاح", isSecure: true)
                        HissnTextEditor(title: "ملاحظات", text: $notes, minHeight: 80)

                        if !secret.isEmpty {
                            Button {
                                clipboard.copy(secret)
                                dismiss()
                            } label: {
                                Label("نسخ آمن (يُمسح بعد 30 ثانية)", systemImage: "doc.on.clipboard.fill")
                                    .font(.headline)
                                    .foregroundColor(Theme.cyan)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(Theme.stroke, lineWidth: 1)
                                    )
                            }
                        }

                        if item != nil {
                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Label("حذف العنصر", systemImage: "trash.fill")
                                    .font(.headline)
                                    .foregroundColor(Theme.danger)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(item == nil ? "عنصر جديد" : "تفاصيل العنصر")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }
                        .disabled(!canSave)
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                "حذف هذا العنصر نهائيًا؟",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("حذف", role: .destructive) {
                    if let item = item {
                        store.delete(item)
                        Haptics.warning()
                    }
                    dismiss()
                }
                Button("إلغاء", role: .cancel) {}
            }
            .onAppear {
                if let item = item {
                    title = item.title
                    username = item.username
                    secret = item.secret
                    notes = item.notes
                    category = item.category
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        if let item = item {
            var updated = item
            updated.title = trimmedTitle
            updated.username = username
            updated.secret = secret
            updated.notes = notes
            updated.category = category
            store.update(updated)
        } else {
            store.add(VaultItem(
                title: trimmedTitle,
                username: username,
                secret: secret,
                notes: notes,
                category: category
            ))
        }
        Haptics.success()
        dismiss()
    }
}
