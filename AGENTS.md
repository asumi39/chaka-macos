# AGENTS.md — chaka-macos · Agent Handoff Handbook

`chaka-macos` is the native macOS client for **Chaka** (SwiftPM, `SwiftUI`, `AppKit`, `WKWebView`), driving `chaka-core` over Unix domain sockets (`chaka.sock` / `/var/run/chaka-kernel.sock`).

> Any AI agent taking over this repository should read this file together with `chaka-core/AGENTS.md`, `chaka-core/docs/ARCHITECTURE.md`, and `chaka-core/docs/DESIGN-SYSTEM.md`. No prior chat history is required.

## Ecosystem Map

| Repository | Visibility | Stack | Status |
| --- | --- | --- | --- |
| `asumi39/chaka-core` | Public (MIT) | Go 1.24 · `mihomo v1.19.36` · `sing-tun@v0.4.30` | **Production · `v0.1.2`** |
| `asumi39/chaka-macos` | Public (MIT) | SwiftPM · SwiftUI · AppKit · WKWebView | **Production · `v0.1.2`** |
| `asumi39/chaka-windows` | Public (MIT) | .NET 8 · WinUI 3 (`ARM64` + `x64`) · WebView2 · Inno Setup 6 | **Preview · `v0.1.1`** |
| `asumi39/chaka-linux` | Public (MIT) | Rust · GTK4 / Libadwaita · systemd | Scaffold |
| `asumi39/chaka-android` | Public (MIT) | Kotlin · Jetpack Compose · VpnService | **Preview · `v0.1.0`** |
| `asumi39/chaka-ios` | Public (MIT) | SwiftUI · `NEPacketTunnelProvider` | **Preview · `v0.1.0`** |

## Shared Product Principles & Non-Negotiable Invariants

- **"Less is More" minimalism** + **V2-2d Obsidian Indigo** palette (`#0E1320` canvas, `#161E31` surface, `#7B9CFF` accent), Chakana emblem, and intentional country flag emojis.
- **Versioning policy**: Major/minor bumps (`X.Y.0`) are full-stack feature updates synchronized across all repositories; patch bumps (`X.Y.Z`) are per-repo bug fixes and do **not** bump unrelated repositories. Client CI / `build-core.sh` checks validate major.minor (`X.Y.*`) compatibility against `chaka-core`.
- **Zero hardcoded service domains**: Never embed private backend hostnames, IPs, or tokens in public source, tests, docs, or release notes. Endpoints, sync intervals, update feed URLs, minimum versions, and optional H5 announcements come solely from the backend live runtime JSON (no manual update-source override UI).
- **Decoupled daemon vs. root TUN helper**:
  - User-space `chaka-daemon` runs on `chaka.sock` and auto-restarts silently when bundled `BinarySHA256` changes.
  - Root LaunchDaemon `xyz.asumi.chaka.kernel` runs on `/var/run/chaka-kernel.sock` (with automatic cleanup/migration from legacy `xyz.asumi.chaka.daemon`). Staleness is judged **exclusively** by `(ProtocolVersion, HelperVersion, MihomoVersion)` — **never** `BinarySHA256`.
- **Official Tailscale browser OAuth** + single-active multi-tailnet switching.
- **4-tier HTTPS latency color scale** (`ChakaTheme.swift`): `< 300 ms` green `#3ECF8E`, `300–699 ms` amber `#F0B429`, `700–1199 ms` warm orange `#F0883E`, `>= 1200 ms` / timeout red `#EF7A82`.
- **Trilingual UI**: `en`, `zh-Hans`, `zh-Hant` (`Localization.swift`), parity enforced by `LocalizationTests.swift`.
- **Clean synchronous quit**: `ChakaAppDelegate` calls `shutdownDaemonSync()` on Quit to send `core.shutdown`, stop listeners/TUN, clear system proxy, and flush DNS cache.

## Architecture & Key Files

- `Package.swift`: Dual SwiftPM targets (`ChakaKit` library + `ChakaMacOS` executable) and `ChakaKitTests`.
- `Sources/ChakaKit/`:
  - `ProtocolV1.swift`: Wire types matching `chaka-core/protocol/v1`.
  - `CoreTransport.swift`: Unix socket JSON-RPC client.
  - `DaemonManager.swift`: Bundled user daemon lifecycle (`BinarySHA256` auto-refresh), root `xyz.asumi.chaka.kernel` LaunchDaemon install/upgrade, legacy `xyz.asumi.chaka.daemon` migration, and synchronous `shutdownDaemonSync()`.
  - `AppStore.swift`: Observable application state and RPC actions.
  - `AppUpdater.swift`: Streaming HTTPS downloader, mandatory `CryptoKit.SHA256` check for background auto-staging, `.zip`/`.dmg` extraction, `Info.plist`/`codesign` verification, and atomic swap + relaunch.
  - `LaunchPreferences.swift`: Autostart & silent-launch preferences.
  - `Localization.swift`: Trilingual string table (`en` / `zh-Hans` / `zh-Hant`).
- `Sources/ChakaMacOS/`:
  - `App/`: `ChakaApp.swift`, `ChakaAppDelegate.swift`, `MainWindowHost.swift`, `PopoverHost.swift`.
  - `Announcement/`: `AnnouncementWindowView.swift`, `ChakaWebView.swift` (`WKWebView`, `#0E1320` background, injected `--chaka-*` CSS tokens, `window.chaka` bridge).
  - `Dashboard/`: `HeroCoreView`, `TrafficSparklineCard`, `DailyActivityStrip`, `TailnetStripView`, `NodeListSection`, `NodeRowView`, `PriorityBannerView`, `ControlFooterBar`, `BootstrapStatusView`, `SurfaceTopBar`, `ChakaSurface`.
  - `DesignSystem/`: `ChakaTheme.swift`, `ChakaFont.swift`, `ChakaChrome.swift`, `ChakaButtonStyles.swift`, `ChakaFormComponents.swift`, `ChakanaEmblem.swift`.
  - `Settings/`: `SettingsWindowView.swift` and 4 tabs (`GeneralSettingsTab`, `NetworkSettingsTab`, `UpdatesSettingsTab`, `AccountSettingsTab`).
  - `SignIn/`, `Tailnet/`, `Utilities/TrayIconLoader.swift`, `Resources/tray-*@2x.png`.
- `Tests/ChakaKitTests/`: `AppUpdaterTests`, `LaunchPreferencesTests`, `LocalizationTests`, `TransportTests`.
- `scripts/build-app.sh` & `scripts/package-release.sh`: Build, bundle `chaka-daemon`, sign, and package `.zip`/`.dmg` + LF `SHA256SUMS.txt`.

## Build, Test & Verification Commands

```bash
set -euo pipefail

# Unit tests (no GUI required)
swift test

# Build & sign release bundle (bundles chaka-daemon from ../chaka-core)
./scripts/build-app.sh --release

# Validate bundle metadata and code signature
plutil -lint build/Chaka.app/Contents/Info.plist
codesign --verify --deep --strict build/Chaka.app

# Package release artifacts (zip + LF SHA256SUMS.txt)
./scripts/package-release.sh
```

## Known Pitfalls & Lessons Learned

1. **Silent-launch popup suppression bug**: Never keep a permanent `let shouldStartSilently = true` flag on `ChakaAppDelegate` — it blocks `MainWindowHost` from presenting H5 announcement popups even after the user opens the main window. Keep mutable `isAwaitingInitialSilentSuppression`, cleared on initial suppression, activate, or `showMainWindow`.
2. **Swift 6 actor isolation in `AppUpdater.swift`**: `applyStagedUpdateAndRelaunch` calls `beforeExit` and must remain `@MainActor`-isolated.
3. **Standalone `LabeledContent` alignment**: Outside a `Form`, `LabeledContent` centers its label/value awkwardly in SwiftUI on macOS. Use full-width `HStack { Text(label); Spacer(); Text(value) }` rows (as done in `AccountSettingsTab`).
4. **Always rebuild/re-sign `Chaka.app` after `chaka-core` changes**: `build-app.sh` embeds the compiled `chaka-daemon` binary inside the `.app` bundle.
5. **Reused daemon teardown on Quit**: Always send synchronous `core.shutdown` over IPC on Quit even when `Chaka.app` reconnected to an already-running daemon; otherwise system proxy / DNS can remain active.
6. **Never touch `Bundle.module` inside a packaged `.app` bundle**: SwiftPM's generated `resource_bundle_accessor` varies across toolchains and can crash immediately at launch with `"could not load resource bundle"` if it never checks `Contents/Resources`. Copy tray PNGs directly into `Contents/Resources/`, resolve via `Bundle.main` (falling back to `Bundle(url:)` for nested `ChakaMacOS_ChakaMacOS.bundle`), and keep `Bundle.module` strictly for non-`.app` runs (`swift run` / unit tests). Always run the isolated `--smoke-test` launch check on native builds (CI runs an `x86_64` debug bundle on `macos-15-intel` before cross-compiling `arm64`).

## Current Status & Next Steps

- **HEAD status**: `v0.1.2` patch release — fixes packaged `.app` startup crash by avoiding `Bundle.module` in `TrayIconLoader.swift`, ships tray PNGs directly in `Contents/Resources/`, adds side-effect-free `--smoke-test` startup verification in `build-app.sh` and CI, and bundles `chaka-core v0.1.2` (cross-OS update asset guard + background check platform persistence).
- **Next steps**: Keep `ProtocolV1.swift`, `Localization.swift`, and `ChakaTheme.swift` aligned with `chaka-windows` and `chaka-core`; prepare shared SwiftUI views/tokens for `chaka-ios`.
