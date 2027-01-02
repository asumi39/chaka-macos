import AppKit
import ChakaKit
import SwiftUI

struct DebugConsoleWindowView: View {
    let store: AppStore

    @State private var entries: [LogEntry] = []
    @State private var stats: RuntimeStats?
    @State private var coreLogLevel: String = "info"
    @State private var lastCoreSeq: UInt64 = 0
    @State private var isLive = true
    @State private var levelFilter: String = "all"
    @State private var sourceFilter: String = "all"
    @State private var searchText: String = ""
    @State private var copiedFeedback = false
    @State private var daemonOffline = false

    private static let maxDisplayEntries = 1500
    private static let sources = ["all", "core", "mihomo", "helper", "sub", "tailscale", "sysproxy", "updater", "ipc", "client"]
    private static let levels = ["all", "debug", "info", "warn", "error"]
    private static let coreLevels = ["error", "warn", "info", "debug"]

    private var l10n: L10n { store.l10n }

    private var filteredEntries: [LogEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            if levelFilter != "all" && entry.level.lowercased() != levelFilter {
                return false
            }
            if sourceFilter != "all" && entry.source.lowercased() != sourceFilter {
                return false
            }
            if !query.isEmpty {
                let hay = "\(entry.source) \(entry.level) \(entry.message)".lowercased()
                if !hay.contains(query) {
                    return false
                }
            }
            return true
        }
    }

    var body: some View {
        ZStack {
            ChakaBackdrop()

            VStack(spacing: 0) {
                headerBar
                    .padding(.leading, 76)
                    .padding(.trailing, ChakaTheme.pageMargin)
                    .frame(height: 36)
                    .background(WindowDragArea())

                VStack(spacing: 10) {
                    statsCard
                    filterToolbar
                    logViewport
                }
                .padding(.horizontal, ChakaTheme.pageMargin)
                .padding(.bottom, ChakaTheme.pageMargin)
                .padding(.top, 4)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .task {
            await pollOnce()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                if isLive {
                    await pollOnce()
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Text(l10n.text(.debugConsoleTitle))
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)

            HStack(spacing: 5) {
                Circle()
                    .fill(isLive ? (daemonOffline ? ChakaTheme.warning : ChakaTheme.positive) : ChakaTheme.faint)
                    .frame(width: 6, height: 6)
                Text(isLive ? l10n.text(.debugLive) : l10n.text(.debugPaused))
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(isLive ? ChakaTheme.porcelain : ChakaTheme.muted)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(ChakaTheme.surface))
            .overlay(Capsule().strokeBorder(ChakaTheme.hairline, lineWidth: 1))

            Spacer()

            Button {
                isLive.toggle()
            } label: {
                Text(isLive ? l10n.text(.debugPause) : l10n.text(.debugResume))
            }
            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))

            Button {
                copyLogs()
            } label: {
                Text(copiedFeedback ? l10n.text(.debugCopied) : l10n.text(.debugCopyLogs))
            }
            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))

            Button {
                Task {
                    await store.clearAllLogs()
                    entries = []
                }
            } label: {
                Text(l10n.text(.debugClear))
            }
            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
        }
    }

    private var statsCard: some View {
        ChakaCard(padding: 10, cornerRadius: ChakaTheme.radiusCard) {
            HStack(spacing: 14) {
                if let s = stats {
                    statItem("Core", "v\(s.coreVersion)")
                    statItem("PID", "\(s.pid)")
                    statItem("Up", formatUptime(s.uptimeSeconds))
                    statItem("Heap", "\(ByteFormat.human(s.heapAllocBytes)) / \(ByteFormat.human(s.heapSysBytes))")
                    statItem("GC", "\(s.numGC)")
                    statItem("GR", "\(s.goroutines)")
                    statItem("Conn", "\(s.connections)")
                    statItem("Traffic", "↑\(ByteFormat.human(s.uploadBytes)) ↓\(ByteFormat.human(s.downloadBytes))")
                } else {
                    Text(daemonOffline ? l10n.text(.offline) : "—")
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.muted)
                }
                Spacer()
            }
        }
    }

    private func statItem(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(ChakaTheme.faint)
            Text(value)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(ChakaTheme.porcelain)
        }
    }

    private var filterToolbar: some View {
        HStack(spacing: 8) {
            Picker("", selection: $levelFilter) {
                ForEach(Self.levels, id: \.self) { lvl in
                    Text(lvl == "all" ? l10n.text(.debugAllLevels) : lvl.uppercased()).tag(lvl)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 280)

            Picker("", selection: $sourceFilter) {
                ForEach(Self.sources, id: \.self) { src in
                    Text(src == "all" ? l10n.text(.debugAllSources) : src).tag(src)
                }
            }
            .labelsHidden()
            .frame(width: 120)

            TextField(l10n.text(.debugSearchPlaceholder), text: $searchText)
                .textFieldStyle(.roundedBorder)
                .font(ChakaFont.caption)

            HStack(spacing: 4) {
                Text(l10n.text(.debugLogLevel))
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.muted)
                Picker("", selection: Binding(
                    get: { coreLogLevel },
                    set: { next in
                        coreLogLevel = next
                        Task {
                            if let applied = await store.setCoreLogLevel(next) {
                                coreLogLevel = applied
                            }
                        }
                    }
                )) {
                    ForEach(Self.coreLevels, id: \.self) { lvl in
                        Text(lvl.uppercased()).tag(lvl)
                    }
                }
                .labelsHidden()
                .frame(width: 82)
            }
        }
    }

    private var logViewport: some View {
        let rows = filteredEntries
        return ScrollViewReader { proxy in
            ScrollView {
                if rows.isEmpty {
                    Text(l10n.text(.debugNoLogs))
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.faint)
                        .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(rows) { entry in
                            HStack(alignment: .top, spacing: 6) {
                                Text(shortTime(entry.time))
                                    .foregroundStyle(ChakaTheme.faint)
                                    .frame(width: 78, alignment: .leading)
                                Text(entry.level.uppercased())
                                    .fontWeight(.semibold)
                                    .foregroundStyle(levelColor(entry.level))
                                    .frame(width: 42, alignment: .leading)
                                Text("[\(entry.source)]")
                                    .foregroundStyle(ChakaTheme.cobaltBright)
                                    .frame(width: 72, alignment: .leading)
                                Text(entry.message)
                                    .foregroundStyle(ChakaTheme.porcelain.opacity(0.92))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .id(entry.id)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                    .fill(Color(red: 0x0A / 255.0, green: 0x0F / 255.0, blue: 0x1A / 255.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
            )
            .onChange(of: rows.last?.id) { _, lastID in
                if isLive, let lastID {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
    }

    private func pollOnce() async {
        let localSnapshot = store.clientLogs.snapshot()
        var mergedCore = entries.filter { $0.source != "client" }
        if let res = await store.tailLogs(afterSeq: lastCoreSeq, limit: 200) {
            daemonOffline = false
            stats = res.stats
            coreLogLevel = res.logLevel
            if res.nextSeq > lastCoreSeq {
                lastCoreSeq = res.nextSeq
            }
            let incoming = res.entries ?? []
            if !incoming.isEmpty {
                let existingKeys = Set(mergedCore.map(\.id))
                for e in incoming where !existingKeys.contains(e.id) {
                    mergedCore.append(e)
                }
            }
        } else {
            daemonOffline = true
        }

        var combined = mergedCore + localSnapshot
        combined.sort { lhs, rhs in
            if lhs.time != rhs.time { return lhs.time < rhs.time }
            return lhs.seq < rhs.seq
        }
        if combined.count > Self.maxDisplayEntries {
            combined.removeFirst(combined.count - Self.maxDisplayEntries)
        }
        entries = combined
    }

    private func copyLogs() {
        var lines: [String] = []
        lines.append("Chaka v\(store.appVersion) Debug Log")
        if let s = stats {
            lines.append("core=v\(s.coreVersion) pid=\(s.pid) os=\(s.goos)/\(s.goarch) up=\(s.uptimeSeconds)s heap=\(ByteFormat.human(s.heapAllocBytes))/\(ByteFormat.human(s.heapSysBytes)) gc=\(s.numGC) gr=\(s.goroutines) conn=\(s.connections) upBytes=\(s.uploadBytes) downBytes=\(s.downloadBytes)")
        }
        for e in filteredEntries {
            lines.append("\(e.time) [\(e.level.uppercased())] [\(e.source)] \(e.message)")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        copiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copiedFeedback = false
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "error": return ChakaTheme.danger
        case "warn", "warning": return ChakaTheme.warning
        case "debug": return ChakaTheme.faint
        default: return ChakaTheme.positive
        }
    }

    private func shortTime(_ iso: String) -> String {
        if let tIdx = iso.firstIndex(of: "T") {
            let rest = iso[iso.index(after: tIdx)...]
            return String(rest.prefix(12)).replacingOccurrences(of: "Z", with: "")
        }
        return String(iso.prefix(12))
    }

    private func formatUptime(_ secs: Int64) -> String {
        let s = max(0, secs)
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m\(s % 60)s" }
        return "\(s / 3600)h\((s % 3600) / 60)m"
    }
}
