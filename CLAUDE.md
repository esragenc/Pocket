# Pocket

Slogan: **What's in my Pocket**

Personal budget, expense tracking and debt planning app. Single user (Esra), iOS, SwiftUI. No server, no login, no database. The only external service is Frankfurter for exchange rates (read-only).

Roadmap, feature list, finance algorithm and color palette: https://claude.ai/artifact/6j3BpxgAcuUgn7ZSJ7PGhF

## Way of working: teach and write

Esra has not written Swift before; Esra knows React Native / TypeScript. In this project Claude writes the code and Esra learns Swift by reading it. In every session:

- When a new Swift or SwiftUI concept is used for the first time, explain it in chat in 2-4 sentences: what it is, why it is here, and one sentence on the TypeScript/React equivalent if there is one. Do not explain the same concept twice.
- Use short teaching comments in code that start with `// NOT:`, only where the concept first appears. Write why it is done this way, not what it does.
- When each feature is finished, give a 3-5 item summary titled "Bu adımda öğrendiklerin" ("What you learned in this step").
- For decisions with alternatives (struct/class, @State/@Binding, protocol/closure), state the choice and the reason in one sentence.
- If Esra asks "why", explain the design rationale of the language or framework; do not just say "that's how it's done".
- Replies are in Turkish. Code, type and file names are in English. Repository documentation (README, docs, this file) is in English.

## Architecture

Three targets, one Xcode project:

```
Pocket/
  PocketCore/        Pure Swift. No UI, no imports other than Foundation.
    Models/          Profile, Expense, Category, Income, FixedExpense, Debt, QuickTemplate,
                     SpendingPlan (cycle plan), Envelope, CategoryTarget, MonthlyReport
    Repository/      PocketRepository (protocol), LocalJSONRepository, InMemoryRepository
    Finance/         BudgetEngine, EnvelopeAllocator, DebtSimulator, SalaryCycle, ReportBuilder
    Formatting/      Money, DateFormatting
  PocketApp/         SwiftUI app
    App/             PocketApp.swift, AppState
    DesignSystem/    Theme (color, font, spacing tokens), shared components
    Features/        Onboarding, Home, AddExpense, Envelopes, Payments, Debts, Report, History, Profile
  Pocket/Shared/     Shared by app + widget: SharedStorage (App Group), Intents (AppIntent, Siri, DeepLink)
  Widgets/           WidgetKit: TodayWidget, LockScreenWidget, AddExpenseControl (iOS 18)
  PocketCoreTests/   Unit tests for Finance and Repository
```

- Logic always lives in `PocketCore`. No calculations inside views. This separation is meant to ease a future Android (Kotlin) port.
- Targets iOS 17+. State management uses `@Observable` (not ObservableObject). Single source of truth: `AppState`, distributed through the Environment.
- Each feature folder holds `XView.swift` and, if needed, `XViewModel.swift`. A ViewModel holds only view-specific presentation logic.
- Every View gets a `#Preview`; sample data comes from `PreviewData`.

## Data

- Screens never access data directly. Flow: View → AppState → `PocketRepository` (protocol) → concrete store. Protocol functions are `async throws` and designed like remote API calls (`expenses(in cycle:)`, `save(_ expense:)`, `plan(for cycle:)`, `report(for cycle:)`). A future move to CloudKit or Supabase means only a new repository class; View and AppState do not change.
- The first version is `LocalJSONRepository`: files in the App Group container (`group.com.whatsinmypocket.pocket`). The widget reads the same files.
- File layout: `profile.json`, `categories.json`, `debts.json`, `templates.json` are small and always in memory; `months/YYYY-MM.json` holds plan + envelopes + expenses + closing report per cycle. The open month is in memory; past months are read on demand.
- `InMemoryRepository` is for tests and `#Preview`; fake data comes from `PreviewData`.
- Writes are atomic: to a temporary file first, then `replaceItemAt`.
- The format is platform-independent: dates are ISO 8601 strings, money is `Int` kuruş (the `Money` type), no Apple-specific types, `schemaVersion` in every record.
- The monthly cycle starts on payday (`SalaryCycle`); for Esra, the 1st of the month. It is asked at first launch and can be changed in Profile. Weeks are counted in 7-day blocks from the start of the cycle.
- Budget model: income − fixed expenses − debt payments − planned extra expenses = remainder. The remainder is split into envelopes (`Envelope`); the default template is Essentials / Fun / Savings, and the user can change it. Monthly, weekly and daily remaining amounts are calculated for each envelope. At the start of a cycle the app asks "any planned extra expenses this month?"; at the end of the cycle a `MonthlyReport` is generated and stored.
- Category target (`CategoryTarget`): amount + `recurrence` (.monthly or .once(cycle)). A target reserves a share from within the envelope the category belongs to.
- Shared category: `Category.sharing` (nil or `SharingRule` = number of people or percentage). An expense is always stored at its full amount (`amount`), and `myShare` counts against the budget; it can be turned off per expense with `sharingOverride`. Shared expenses record `paidBy` (.me by default, .other): if I paid, the other person owes me their share; if they paid, I owe them. `SettlementBalance` computes this difference as a single number; it is reset with "paid" and included in the report.
- Entry screen principle: every extra option (shared/who paid, instalments, note) comes with a default and changes with a single swipe or tap. The only required steps to save an expense are amount and category.

## Code standards

- Swift API Design Guidelines. Clear, readable names, no abbreviations.
- `private` by default; everything exposed is exposed deliberately.
- No force unwrap (`!`) and no `try!`. Exit early with `guard let`.
- No singletons. Dependencies come from init or the Environment.
- Everything repeated is shared: money format `Money.formatted`, dates `DateFormatting`, spacing `Spacing`, colors `Theme.Color`, corner radii `Radius`. No hard-coded numbers or raw hex in views.
- Shared components live under `DesignSystem/Components`: `AmountText`, `PillButton`, `Card`, `ProgressRing`, `CategoryChip`. If a similar view is written three times, extract a component.
- Functions are short and do one thing. A view body over 40 lines is split up.
- Every finance function in `PocketCore` gets a test. Test first, then implementation, is preferred.
- Comments are only for "why". The code explains what it does through its names.
- Currency: `Profile.currencyCode` is the base currency (GBP/TRY/EUR/USD; Esra uses GBP). Income, fixed expense and debt records carry an optional `currencyCode` (nil = base currency); totals are converted to the base currency with `Profile.converter`. Expense `amount` is in the base currency, and the foreign amount on the receipt is `originalAmount/originalCurrency`. Rates are fetched with `FrankfurterRateProvider` (ECB, free, no key) at launch and every 12 hours; this is the app's only network call. Tests use `StaticRateProvider`.
- Localization: two languages, Turkish (default) and English. All text comes from the String Catalog (`Localizable.xcstrings`) via `String(localized:)`; no raw Turkish text in code. Money and dates are formatted by the device `Locale`; the currency is chosen in settings, TRY by default.

## Design system

Light mode: pastel set (mist blue #DDE6F0, sage #D8E6D2, lemon #F1F6B8, anthracite #202124, pearl white #F7F7FA) with a navy accent; the reference is the UI image Esra shared on 9 October. Night mode: cream and sage on navy (unchanged).

| Token | Light mode (pastel set) | Night mode |
|---|---|---|
| background | #F7F7FA pearl white | #1A2140 navy |
| surface | #FFFFFF | #242C52 |
| surfaceRaised | #EEF1F6 | #2A3358 |
| line | #E3E7EE | #2E3760 |
| textPrimary | #202124 anthracite | #EFE6D3 |
| textSecondary | #6E7686 | #B4A98F |
| accent | #3B4A7A navy | #B4BE7A sage |
| accentDeep | #24305E | #C9D49A |
| accentSoft | #DDE6F0 mist blue | #343D3A |
| accentButton / onAccentButton | #F1F6B8 lemon / #202124 | #B4BE7A / #1A2140 |
| fab / onFab | #202124 / #F1F6B8 | #B4BE7A / #1A2140 |

Category colors (light fill + dark text pairs): mauve #B1777B, blossom #F2D3D0, pastel blue #C1DBE8, wedgewood #A5BDD5, pond #8DB2A2, caramel #E1C781, soft terracotta #D98466, cognac #80582F, oxblood #6B2E3A, burgundy #43302E, classic blue #19305E, pink lavender #C9A1B0, court blue #7D82B4.

- Colors are `Color(light:dark:)` pairs in `DesignSystem/Theme.swift`; views use only `Theme.xxx` and `Theme.colors(for:)`.
- Font: system (SF); large numbers use `.rounded` and `monospacedDigit()`.
- Icons are SF Symbols.
- Entry screen reference is the Oasis water tracker: ring (% of the month spent), large number (left today), quick-pick chips, one large add button.
- Animation uses SwiftUI's own tools: `withAnimation`, `contentTransition(.numericText())`, `matchedGeometryEffect`. No external libraries.
- Haptics on every save (`sensoryFeedback`).

## Workflow

- The project file is generated with XcodeGen: `xcodegen generate` (project.yml is the single source; .xcodeproj is not in git). The signing team ID lives in `Config/Local.xcconfig`, which is not in git.
- Core tests: `cd Packages/PocketCore && swift test` (no simulator needed).
- Simulator build: `xcodebuild -project Pocket.xcodeproj -scheme Pocket -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build CODE_SIGN_IDENTITY="-" build`. Ad-hoc signing (`-`) embeds the App Group entitlement; with `CODE_SIGNING_ALLOWED=NO`, widget data sharing does not work.
- Install: `xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Pocket.app && xcrun simctl launch booted com.whatsinmypocket.pocket`.
- Environment: macOS 27 + Xcode 27 (updated 13 October 2026; Xcode 16.2 could not compile the asset catalog on this macOS). The app icon is in `Pocket/Resources/Assets.xcassets`, with light and dark versions.
- TestFlight: `scripts/testflight.sh <ISSUER_ID>` archives and uploads to App Store Connect. The API key is `~/.private_keys/AuthKey_*.p8` (Admin role; App Manager is not enough for cloud signing). Use `scripts/asc_api.py` for device and capability registration. The first build was uploaded on 13 October 2026 (1.0, build 1). `CURRENT_PROJECT_VERSION` is bumped for every upload.
- Git: branches `dev` → `staging` → `prod`. Daily work happens on `dev`; `staging` is TestFlight, `prod` is release. Remote: github.com/esragenc/Pocket (public: never commit personal data, real finances or keys). Commit messages are in Turkish and short; every commit must build.
- Before calling a feature done, build it, run it in the simulator and look at it.
- Small steps. Every step is left in a building state.
- The feature list is on the artifact page; items are added/removed with ArtifactData, and no new tasks are opened.
- New ideas are weighed against the "entry in 3 seconds" principle. Out of scope: bank integration, receipt OCR, multiple currencies, shared wallet, investments.
