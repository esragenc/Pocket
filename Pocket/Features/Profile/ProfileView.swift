import SwiftUI
import PocketCore

/// Profil: özet + üç sayfa. "Gelir ve giderler" (gelirler, birikim, sabit giderler), "Plan" (maaş günü, zarflar,
/// kategoriler, ileriye bakış), "Ayarlar" (para birimi, bildirim, kilit, yedek, sıfırla).
///
/// NOT: Bölümler aynı dosyada kaldı; sayfalar sadece hangi bölümleri gösterdiğine karar veriyor. Sheet'ler kökte,
/// alt sayfalardan tetiklenince de açılır.
struct ProfileView: View {
    @Environment(AppState.self) private var appState
    @Environment(AppLock.self) private var appLock
    @State private var editingIncome: IncomeSource?
    @State private var isAddingIncome = false
    @State private var isEditingSavingsFund = false
    @State private var editingExpense: FixedExpense?
    @State private var isAddingExpense = false
    @State private var confirmReset = false
    @State private var notificationsDenied = false

    var body: some View {
        NavigationStack {
            Form {
                if let profile = appState.profile {
                    overview(profile)
                    Section {
                        NavigationLink { incomePage(profile) } label: { Label("Gelir ve giderler", systemImage: "arrow.left.arrow.right") }
                        NavigationLink { planPage(profile) } label: { Label("Plan", systemImage: "calendar") }
                        NavigationLink { settingsPage(profile) } label: { Label("Ayarlar", systemImage: "gearshape") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle("Profil")
            .sheet(isPresented: $isAddingIncome) { EditIncomeView(income: nil) }
            .sheet(item: $editingIncome) { EditIncomeView(income: $0) }
            .sheet(isPresented: $isEditingSavingsFund) { EditSavingsFundView() }
            .sheet(isPresented: $isAddingExpense) { EditFixedExpenseView(expense: nil) }
            .sheet(item: $editingExpense) { EditFixedExpenseView(expense: $0) }
            .confirmationDialog("Tüm veriler silinsin mi?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Hepsini sil", role: .destructive) { Task { await appState.eraseEverything() } }
            } message: {
                Text("Harcamalar, giderler, gelirler ve ayarlar gider. Geri alınamaz.")
            }
            .alert("Bildirim izni kapalı", isPresented: $notificationsDenied) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text("Ayarlar > Pocket > Bildirimler'den açabilirsin.")
            }
        }
    }

    // MARK: - Sayfalar

    private func incomePage(_ profile: Profile) -> some View {
        Form {
            incomesSection(profile)
            savingsFundSection(profile)
            fixedExpensesSection(profile)
        }
        .scrollContentBackground(.hidden).background(Theme.background).themedFormRows()
        .navigationTitle("Gelir ve giderler").navigationBarTitleDisplayMode(.inline)
    }

    private func planPage(_ profile: Profile) -> some View {
        Form {
            salaryDaySection(profile)
            envelopesSection(profile)
            categoriesSection
            outlookSection
        }
        .scrollContentBackground(.hidden).background(Theme.background).themedFormRows()
        .navigationTitle("Plan").navigationBarTitleDisplayMode(.inline)
    }

    private func settingsPage(_ profile: Profile) -> some View {
        Form {
            currencySection(profile)
            notificationsSection(profile)
            securitySection
            dangerSection
        }
        .scrollContentBackground(.hidden).background(Theme.background).themedFormRows()
        .navigationTitle("Ayarlar").navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Bölümler

    private func overview(_ profile: Profile) -> some View {
        let profile = appState.activeProfile ?? profile
        return Section {
            LabeledContent("Aylık gelir", value: profile.monthlyIncome.formatted(currencyCode: profile.currencyCode))
            LabeledContent("Sabit giderler", value: profile.fixedExpensesTotal.formatted(currencyCode: profile.currencyCode))
            LabeledContent("Harcanabilir") {
                Text(profile.availableForSpending.formatted(currencyCode: profile.currencyCode))
                    .foregroundStyle(Theme.accentDeep).fontWeight(.semibold)
            }
        } header: {
            // NOT: Form başlıkları yerel kurala göre büyük harfe çevrilir; İngilizce sloganda "İ" çıkmasın diye kapatıyoruz.
            Text("What's in my Pocket").textCase(nil)
        }
    }

    private func salaryDaySection(_ profile: Profile) -> some View {
        Section("Maaş günü") {
            // NOT: `Binding(get:set:)` ile AppState'teki değere sahte bir @State gibi bağlanırız;
            // Picker her değişimde set'i çağırır, biz de async kaydı başlatırız.
            Picker("Ayın günü", selection: Binding(
                get: { profile.salaryDay },
                set: { day in Task { await appState.setSalaryDay(day) } }
            )) {
                ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
            }
        }
    }

    private func currencySection(_ profile: Profile) -> some View {
        Section {
            NavigationLink {
                CurrencySettingsView()
            } label: {
                LabeledContent("Para birimi ve kur") {
                    if !profile.hasAllRates {
                        Text("Kur eksik: \(profile.missingRateCurrencies.map(Currency.symbol(for:)).joined(separator: ", "))")
                            .foregroundStyle(Theme.danger)
                    } else {
                        Text(profile.exchangeRates.isEmpty
                             ? Currency.symbol(for: profile.currencyCode)
                             : "\(Currency.symbol(for: profile.currencyCode)) · \(profile.exchangeRates.count) kur \(profile.autoUpdateRates ? String(localized: "otomatik") : String(localized: "elle"))")
                    }
                }
            }
        }
    }

    private func incomesSection(_ profile: Profile) -> some View {
        Section {
            ForEach(profile.incomes) { income in
                Button { editingIncome = income } label: {
                    LabeledContent {
                        Text(income.amount.formattedWithBase(code: income.currencyCode, converter: profile.converter))
                    } label: {
                        Text(income.name)
                        if let caption = PeriodLabel.caption(kind: income.kind, period: income.period, appState: appState) {
                            Text(caption).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .foregroundStyle(Theme.textPrimary)
                }
            }
            Button { isAddingIncome = true } label: { Label("Gelir ekle", systemImage: "plus") }
        } header: {
            Text("Gelirler")
        }
    }

    private func legacyEstimateItem(_ profile: Profile) -> FixedExpense {
        FixedExpense(name: String(localized: "Sabit giderler"), amount: profile.fixedExpensesEstimate, dueDay: profile.salaryDay, currencyCode: profile.fixedExpensesEstimateCurrency)
    }

    private func savingsFundSection(_ profile: Profile) -> some View {
        Section {
            if let fund = profile.savingsFund, let runway = appState.runway {
                Button { isEditingSavingsFund = true } label: {
                    LabeledContent("Kalan birikim", value: runway.remaining.formattedWithBase(code: fund.currencyCode, converter: profile.converter))
                        .foregroundStyle(Theme.textPrimary)
                }
                LabeledContent("Kalan ay", value: "\(runway.monthsLeft) / \(runway.plannedMonths)")
                LabeledContent("Aylık pay", value: profile.savingsMonthlyDraw.formatted(currencyCode: profile.currencyCode))
            } else {
                Button { isEditingSavingsFund = true } label: { Label("Birikimle plan yap", systemImage: "leaf") }
            }
        } header: {
            Text("Birikim")
        } footer: {
            Text("Maaşın yoksa ya da birikimden de harcıyorsan: toplam tutar aylara bölünür, her ay gelir gibi bütçeye girer.")
        }
    }

    private var outlookSection: some View {
        Section {
            NavigationLink { ProjectionView() } label: {
                Label("İleriye bakış: 12 ay", systemImage: "chart.line.uptrend.xyaxis")
            }
        } footer: {
            Text("Ay ay nakit: hangi ay eksiye düşersin, ne zaman toparlarsın, hedef için ayda en fazla ne harcayabilirsin.")
        }
    }

    private func fixedExpensesSection(_ profile: Profile) -> some View {
        Section {
            ForEach(profile.fixedExpenses) { expense in
                Button { editingExpense = expense } label: {
                    LabeledContent {
                        Text(expense.amount.formattedWithBase(code: expense.currencyCode, converter: profile.converter))
                    } label: {
                        Text(expense.name)
                        Text(expense.recurrence.isMonthly ? "Her ayın \(expense.dueDay). günü" : "Yılda bir")
                        if let caption = PeriodLabel.periodText(expense.period, appState: appState) {
                            Text(caption).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                        }
                        if let card = expense.chargedToDebtID.flatMap({ id in profile.debts.first { $0.id == id } }) {
                            Text("\(card.institution) kartından").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .foregroundStyle(expense.isActive ? Theme.textPrimary : Theme.textSecondary)
                }
            }
            // NOT: Eski profillerde ilk açılış toplamı ayrı bir "tahmin" alanında. Kalem yoksa onu da satır olarak
            // gösteririz; düzenleyip kaydedince gerçek kaleme dönüşür ve tahmin silinir.
            if profile.fixedExpenses.isEmpty, !profile.fixedExpensesEstimate.isZero {
                Button { editingExpense = legacyEstimateItem(profile) } label: {
                    LabeledContent {
                        Text(profile.fixedExpensesEstimate.formattedWithBase(code: profile.fixedExpensesEstimateCurrency, converter: profile.converter))
                    } label: {
                        Text("Sabit giderler")
                        Text("İlk açılışta girilen toplam")
                    }
                    .foregroundStyle(Theme.textPrimary)
                }
            }
            Button { isAddingExpense = true } label: { Label("Sabit gider ekle", systemImage: "plus") }
        } header: {
            Text("Sabit giderler")
        } footer: {
            Text("Toplamı tek kalem olarak bırakabilir ya da kira, fatura, abonelik diye bölebilirsin. Bütçe kalemlerin toplamını kullanır.")
        }
    }

    private func envelopesSection(_ profile: Profile) -> some View {
        Section {
            NavigationLink {
                EnvelopeTemplateView()
            } label: {
                LabeledContent("Zarf şablonu") {
                    Text(profile.envelopeTemplate.map(\.name).joined(separator: " · ")).lineLimit(1)
                }
            }
        } header: {
            Text("Zarflar")
        } footer: {
            Text("Harcanabilir tutar her ay bu şablona göre zarflara bölünür. Maaş günü planında o aya özel değiştirebilirsin.")
        }
    }

    private var categoriesSection: some View {
        Section {
            NavigationLink {
                CategoriesView()
            } label: {
                LabeledContent("Kategoriler") {
                    Text("\(appState.categories.count)").foregroundStyle(Theme.textSecondary)
                }
            }
        } footer: {
            Text("Ad, ikon, renk, aylık hedef ve ortak bölüşme burada.")
        }
    }

    private func notificationsSection(_ profile: Profile) -> some View {
        Section {
            Toggle("Hatırlatıcılar", isOn: Binding(
                get: { profile.notificationsEnabled },
                set: { enabled in
                    Task {
                        if enabled, await appState.requestNotificationPermission() == false {
                            notificationsDenied = true
                            return
                        }
                        await appState.setNotificationsEnabled(enabled)
                    }
                }
            ))
        } header: {
            Text("Bildirimler")
        } footer: {
            Text("Ödemeden 2 gün önce ve vade günü sabah 09:00. Akşam 21:00'de harcama girmediysen nazik bir hatırlatma. Maaş günü yeni ay özeti.")
        }
    }

    private var securitySection: some View {
        // NOT: `@Bindable` ile @Observable sınıfın property'sine `$` bağlantısı kurulur; Toggle doğrudan yazar.
        @Bindable var lock = appLock
        return Section {
            Toggle("\(appLock.biometryName) ile kilitle", isOn: $lock.isEnabled)
            NavigationLink {
                DataExportView()
            } label: {
                Label("Yedek ve dışa aktarma", systemImage: "externaldrive")
            }
        } header: {
            Text("Güvenlik ve veri")
        } footer: {
            Text("Kilit açıkken uygulama arka planda birkaç saniyeden uzun kalıp öne gelince kimlik doğrulaması ister.")
        }
    }

    private var dangerSection: some View {
        Section {
            Button("Tüm verileri sil", role: .destructive) { confirmReset = true }
        } footer: {
            Text("Pocket 0.1 · Veriler sadece bu telefonda.")
        }
    }
}

#Preview {
    ProfileView().environment(PreviewData.populatedState()).environment(PreviewData.lock)
}
