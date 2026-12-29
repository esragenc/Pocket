# Development guide

How to build, test and release Pocket. For what the app does, see the [README](../README.md). Before each release, go through the [manual test plan](test-plan.md).

## Getting started

```bash
brew install xcodegen
git clone https://github.com/esragenc/Pocket.git && cd Pocket
xcodegen generate
open Pocket.xcodeproj
```

`Pocket.xcodeproj` is not in git; `project.yml` is the single source of truth. Run `xcodegen generate` again after adding files.

The core tests run without a simulator:

```bash
cd Packages/PocketCore && swift test
```

## Branches

| Branch | Purpose |
|---|---|
| `dev` | Day-to-day development; every feature lands here first |
| `staging` | The version sent to TestFlight; taken from `dev` |
| `prod` | App Store / personal device; taken from `staging` and tagged |

Flow: `dev` → `staging` → `prod`. No direct commits to `prod`.

## Installing on your own iPhone

1. In Xcode → Settings → Accounts, add your Apple ID.
2. Create `Config/Local.xcconfig` (ignored by git) with one line, `DEVELOPMENT_TEAM = <your team ID>`, then run `xcodegen generate`; it applies to both targets. Keep "Automatically manage signing" on under Signing & Capabilities, and Xcode registers the App IDs and App Group for you.
3. Change the bundle IDs to your own: `com.whatsinmypocket.pocket` and `com.whatsinmypocket.pocket.widgets`. The App Group ID `group.com.whatsinmypocket.pocket` must be the same in both targets (`project.yml` → `entitlements`) and in `Pocket/Shared/SharedStorage.swift`.
4. Connect the iPhone, select it, and press **Run**. The first time, trust the developer profile on the phone under *Settings > General > VPN & Device Management*.

Note: a free "Personal Team" can install the app on a device, but it does not support **App Groups**, so the widgets cannot see the app's data. Widgets and TestFlight need a paid Apple Developer Program membership.

## TestFlight

1. On the `staging` branch, bump the version in `project.yml` (`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`), then run `xcodegen generate`.
2. In Xcode: **Product > Archive** → **Distribute App > TestFlight & App Store**.
3. Create the app in App Store Connect (the bundle ID must match) and add yourself to the test group.

`scripts/testflight.sh <ISSUER_ID>` does the archive and upload from the command line. It reads the App Store Connect API key from `~/.private_keys`, outside the repository. The team ID comes from `Config/Local.xcconfig`.

## App icon

Light and dark 1024×1024 PNGs live in `Pocket/Resources/Assets.xcassets/AppIcon.appiconset`. Design sources are in [Design/Brand](../Design/Brand/README.md).

## Structure

```
Packages/PocketCore/   Pure Swift: models, finance engine, storage, backup, exchange rates
Pocket/                SwiftUI app (App, DesignSystem, Features, Shared, Resources)
Widgets/               WidgetKit extension
docs/                  Screenshots, this guide and the manual test plan
project.yml            XcodeGen project definition
CLAUDE.md              Architecture decisions and code standards
```
