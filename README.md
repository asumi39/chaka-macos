# chaka-macos

Native macOS client for **Chaka** (`SwiftUI` + `MenuBarExtra`), consuming `chaka-core` via `protocol/v1`.

## Less is More UI

- **Menu Bar Extra**: 3-state monochrome Chakana (`off` / `proxy` / `proxy_tailnet`) with quick power switch, active node, and single-tap Tailnet switcher.
- **Main Window**: Power switch + monthly UTC quota bar, grouped nodes (`US Direct`, `JP Direct`, `JP Residential`, `CF Relay`), Tailnet switcher bar, minimal settings.

## Two-Phase TUN Strategy (`CoreTransport`)

`Sources/ChakaKit/CoreTransport.swift` isolates UI from transport:

1. **Phase 1 (Current — zero paid Apple Developer account required)**: `DaemonSocketTransport` speaks newline-delimited JSON-RPC v1 over a local Unix socket to `chaka-daemon` (System Proxy + optional privileged TUN daemon).
2. **Phase 2 (Future — Apple Developer account available)**: Drop in `NetworkExtensionTransport` backed by `NEPacketTunnelProvider` System Extension with **zero SwiftUI changes**.

## Build

```bash
swift build
```
