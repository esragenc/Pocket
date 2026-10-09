import SwiftUI
import PocketCore

/// Kategori listesi: ad, ikon, renk, hedef ve ortak bölüşme burada düzenlenir.
struct CategoriesView: View {
    @Environment(AppState.self) private var appState
    @State private var editing: SpendingCategory?
    @State private var isAdding = false

    var body: some View {
        Form {
            Section {
                ForEach(appState.categories.sorted { $0.sortOrder < $1.sortOrder }) { category in
                    Button { editing = category } label: {
                        HStack(spacing: Spacing.m) {
                            let colors = Theme.colors(for: category.colorToken)
                            Image(systemName: category.symbol).frame(width: 30, height: 30)
                                .background(colors.fill, in: Circle()).foregroundStyle(colors.ink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.name).foregroundStyle(Theme.textPrimary)
                                Text(detail(category)).font(Typography.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            if category.sharing != nil {
                                Image(systemName: "person.2.fill").foregroundStyle(Theme.colors(for: .courtBlue).ink)
                            }
                        }
                    }
                }
                Button { isAdding = true } label: { Label("Kategori ekle", systemImage: "plus") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .themedFormRows()
        .navigationTitle("Kategoriler")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { EditCategoryView(category: $0) }
        .sheet(isPresented: $isAdding) { EditCategoryView(category: nil) }
    }

    private func detail(_ category: SpendingCategory) -> String {
        var parts: [String] = []
        if let target = category.target {
            let amount = target.amount.formatted(currencyCode: appState.currencyCode)
            parts.append(target.recurrence == .monthly ? String(localized: "Hedef \(amount) / ay") : String(localized: "Hedef \(amount), bu ay"))
        }
        if let sharing = category.sharing {
            parts.append(String(localized: "Ortak, payım %\(sharing.myPercent)"))
        }
        return parts.isEmpty ? String(localized: "Hedef yok") : parts.joined(separator: " · ")
    }
}

/// Tek kategori formu.
struct EditCategoryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: SpendingCategory?
    @State private var name: String
    @State private var symbol: String
    @State private var colorToken: CategoryColorToken
    @State private var hasTarget: Bool
    @State private var targetText: String
    @State private var targetIsMonthly: Bool
    @State private var isShared: Bool
    @State private var myPercent: Int
    @State private var confirmDelete = false

    private let symbols = ["cart.fill", "fork.knife", "cup.and.saucer.fill", "tram.fill", "car.fill", "fuelpump.fill", "doc.text.fill", "sparkles", "tshirt.fill", "bag.fill", "heart.fill", "cross.case.fill", "pawprint.fill", "gift.fill", "book.fill", "gamecontroller.fill", "airplane", "house.fill", "wrench.and.screwdriver.fill", "ellipsis.circle.fill"]

    init(category: SpendingCategory?) {
        existing = category
        _name = State(initialValue: category?.name ?? "")
        _symbol = State(initialValue: category?.symbol ?? "sparkles")
        _colorToken = State(initialValue: category?.colorToken ?? .mauve)
        _hasTarget = State(initialValue: category?.target != nil)
        _targetText = State(initialValue: category?.target.map { $0.amount.formattedPlain() } ?? "")
        _targetIsMonthly = State(initialValue: category?.target?.recurrence == .monthly || category?.target == nil)
        _isShared = State(initialValue: category?.sharing != nil)
        _myPercent = State(initialValue: category?.sharing?.myPercent ?? 50)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (!hasTarget || MoneyParser.parse(targetText) != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ad, örn. Market", text: $name)
                }
                Section("Görünüm") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.s) {
                            ForEach(CategoryColorToken.allCases, id: \.self) { token in
                                Circle().fill(Theme.colors(for: token).ink).frame(width: 28, height: 28)
                                    .overlay(Circle().strokeBorder(Theme.textPrimary, lineWidth: token == colorToken ? 2 : 0))
                                    .onTapGesture { colorToken = token }
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Spacing.s)], spacing: Spacing.s) {
                        ForEach(symbols, id: \.self) { candidate in
                            Image(systemName: candidate).frame(width: 40, height: 40)
                                .background(candidate == symbol ? Theme.colors(for: colorToken).fill : Theme.surfaceRaised, in: Circle())
                                .foregroundStyle(candidate == symbol ? Theme.colors(for: colorToken).ink : Theme.textSecondary)
                                .onTapGesture { symbol = candidate }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                }
                Section {
                    Toggle("Hedef koy", isOn: $hasTarget.animation(.snappy))
                    if hasTarget {
                        MoneyField(text: $targetText, placeholder: "4.000")
                            .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                        Picker("Tekrar", selection: $targetIsMonthly) {
                            Text("Her ay").tag(true)
                            Text("Sadece bu ay").tag(false)
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Hedef")
                } footer: {
                    Text("Bu kategoriye bu ay en fazla ne kadar? Aşınca uyarır, zarfın içinden pay sayılır.")
                }
                Section {
                    Toggle("Ortak kategori", isOn: $isShared.animation(.snappy))
                    if isShared {
                        Stepper("Benim payım %\(myPercent)", value: $myPercent, in: 10...90, step: 5)
                    }
                } header: {
                    Text("Bölüşme")
                } footer: {
                    Text("Ev arkadaşıyla bölüşülen harcamalar. Bütçeden sadece senin payın düşer; girerken 'ben aldım / o aldı' seçersin.")
                }
                if let existing, existing.id != .fixed(8) {
                    Section { Button("Sil", role: .destructive) { confirmDelete = true } } footer: {
                        Text("Bu kategorideki harcamalar 'Diğer'e taşınır.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Yeni kategori" : "Kategoriyi düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(!canSave) }
            }
            .confirmationDialog("Bu kategori silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    guard let existing else { return }
                    Task { await appState.delete(category: existing); dismiss() }
                }
            }
        }
    }

    private func save() {
        let target: CategoryTarget? = hasTarget
            ? MoneyParser.parse(targetText).map { CategoryTarget(amount: $0, recurrence: targetIsMonthly ? .monthly : .once(cycleID: appState.cycle?.id ?? "")) }
            : nil
        let category = SpendingCategory(
            id: existing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            symbol: symbol,
            colorToken: colorToken,
            sortOrder: existing?.sortOrder ?? appState.categories.count,
            target: target,
            sharing: isShared ? SharingRule(myPercent: myPercent) : nil
        )
        Task { await appState.upsert(category: category); dismiss() }
    }
}

#Preview {
    NavigationStack { CategoriesView() }.environment(PreviewData.populatedState())
}
