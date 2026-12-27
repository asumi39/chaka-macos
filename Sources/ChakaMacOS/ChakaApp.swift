import SwiftUI
import ChakaKit

@main
struct ChakaApp: App {
    @State private var connected = false
    @State private var activeTailnet: String? = nil

    var body: some Scene {
        MenuBarExtra("Chaka", systemImage: traySymbolName) {
            Toggle(connected ? "Connected" : "Disconnected", isOn: $connected)
            Divider()
            Menu("Tailnet") {
                Button("Off") { activeTailnet = nil }
                Button("Home (embedded)") { activeTailnet = "home" }
            }
            Divider()
            Button("Quit Chaka") { NSApplication.shared.terminate(nil) }
        }

        WindowGroup("Chaka") {
            ContentView(connected: $connected, activeTailnet: $activeTailnet)
                .frame(minWidth: 340, minHeight: 460)
        }
        .windowResizability(.contentSize)
    }

    private var traySymbolName: String {
        guard connected else { return "square" }
        return activeTailnet == nil ? "square.fill" : "square.inset.filled"
    }
}

struct ContentView: View {
    @Binding var connected: Bool
    @Binding var activeTailnet: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Chaka")
                        .font(.title2.weight(.semibold))
                    Text(connected ? (activeTailnet == nil ? "Proxy Active" : "Proxy + Tailnet") : "Disconnected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $connected)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Tailnet")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Off") { activeTailnet = nil }
                        .buttonStyle(.bordered)
                    Button("Home") { activeTailnet = "home" }
                        .buttonStyle(.bordered)
                }
            }

            Spacer()

            Text("Protocol v\(ProtocolV1.version) · Less is More")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(20)
    }
}
