# chaka-macos

Native macOS client for **Chaka** (`SwiftUI` + `MenuBarExtra`), consuming [`chaka-core`](https://github.com/asumi39/chaka-core) via `protocol/v1`.

## Highlights (v0.2.0)

- **Embedded `mihomo` `v1.19.36` (`with_gvisor`)**: Fast, reliable proxy routing with System Proxy and one-click TUN all-app routing via a privileged `LaunchDaemon` helper.
- **Official Tailscale Browser OAuth**: One-click interactive browser sign-in with single-active multi-tailnet switching (no overlapping routes or MagicDNS collisions).
- **Zero Hardcoded Backend Domains**: Onboards via `chaka://auth?base=<origin>&token=<token>` links or subscription URLs with silent `api_base` / `fallback_bases` migration and HTTP `308` handling.
- **Trilingual UI**: Automatic system locale detection plus manual switching between `English`, `简体中文`, and `繁體中文`.
- **Menu Bar Extra**: 3-state monochrome Chakana (`off` / `proxy` / `proxy_tailnet`) with quick power switch, active node, and single-tap Tailnet switcher.

## Requirements

- macOS 14.0 or later (Apple Silicon `arm64`).

## First Launch (Ad-Hoc Signed Releases)

Release builds are currently ad-hoc signed without a paid Apple Developer ID certificate. If macOS Gatekeeper warns when opening the downloaded app, clear the quarantine attribute once:

```bash
xattr -cr /Applications/Chaka.app
```

## Two-Phase TUN Strategy (`CoreTransport`)

`Sources/ChakaKit/CoreTransport.swift` isolates UI from transport:

1. **Phase 1 (Current — zero paid Apple Developer account required)**: `DaemonSocketTransport` speaks newline-delimited JSON-RPC v1 over a local Unix socket to `chaka-daemon` (System Proxy + optional privileged TUN daemon).
2. **Phase 2 (Future — Apple Developer account available)**: Drop in `NetworkExtensionTransport` backed by `NEPacketTunnelProvider` System Extension with **zero SwiftUI changes**.

## Build, Test & Package

```bash
# Run unit tests
swift test

# Build release Chaka.app (expects ../chaka-core sibling checkout)
./scripts/build-app.sh --release

# Build and package .dmg, .zip, and SHA256SUMS.txt into dist/
./scripts/package-release.sh
```
