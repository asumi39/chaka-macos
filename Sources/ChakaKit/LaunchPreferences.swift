import Foundation

/// Default-enabled Launch at Login and Silent Launch preferences and LaunchAgent manager.
public enum LaunchPreferences {
    public static let launchAtLoginKey = "chaka.launchAtLogin"
    public static let silentLaunchKey = "chaka.silentLaunch"
    public static let launchAgentLabel = "xyz.asumi.chaka.login"

    public static func boolValue(forKey key: String, defaults: UserDefaults = .standard, defaultValue: Bool = true) -> Bool {
        if defaults.object(forKey: key) == nil {
            return defaultValue
        }
        return defaults.bool(forKey: key)
    }

    public static func isLaunchAtLoginEnabled(defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: launchAtLoginKey, defaults: defaults, defaultValue: true)
    }

    public static func isSilentLaunchEnabled(defaults: UserDefaults = .standard) -> Bool {
        boolValue(forKey: silentLaunchKey, defaults: defaults, defaultValue: true)
    }

    public static func hasPersistedAccount(dataDir: String = DaemonPaths.dataDir) -> Bool {
        let accountURL = URL(fileURLWithPath: dataDir).appendingPathComponent("account.json")
        guard let data = try? Data(contentsOf: accountURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = obj["token"] as? String else {
            return false
        }
        return !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Returns true when the app should start silently in the menu bar without presenting the main window.
    /// Brand-new installs without a bound account still open Sign-In once unless launched with `--silent`.
    public static func shouldStartSilently(
        arguments: [String] = CommandLine.arguments,
        silentLaunchEnabled: Bool,
        hasBoundAccountOnDisk: Bool
    ) -> Bool {
        if arguments.contains("--silent") {
            return true
        }
        return silentLaunchEnabled && hasBoundAccountOnDisk
    }
}

public final class LaunchAgentManager: @unchecked Sendable {
    public static let shared = LaunchAgentManager()

    private let agentsDir: URL

    public init(agentsDir: URL? = nil) {
        if let agentsDir {
            self.agentsDir = agentsDir
        } else {
            let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
            self.agentsDir = lib.appendingPathComponent("LaunchAgents", isDirectory: true)
        }
    }

    public var plistURL: URL {
        agentsDir.appendingPathComponent("\(LaunchPreferences.launchAgentLabel).plist")
    }

    @discardableResult
    public func syncCurrentApp(enabled: Bool) throws -> Bool {
        try syncLaunchAgent(enabled: enabled, bundlePath: Bundle.main.bundlePath)
    }

    /// Installs or removes the user LaunchAgent plist. Skips non-`.app` paths (e.g. `swift test`).
    @discardableResult
    public func syncLaunchAgent(enabled: Bool, bundlePath: String?) throws -> Bool {
        let fm = FileManager.default
        if !enabled {
            if fm.fileExists(atPath: plistURL.path) {
                try fm.removeItem(at: plistURL)
            }
            return true
        }
        guard let rawPath = bundlePath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawPath.isEmpty,
              rawPath.hasSuffix(".app") else {
            return false
        }

        try fm.createDirectory(at: agentsDir, withIntermediateDirectories: true)
        let dict: [String: Any] = [
            "Label": LaunchPreferences.launchAgentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", rawPath, "--args", "--silent"],
            "RunAtLoad": true,
            "KeepAlive": false,
            "LimitLoadToSessionType": "Aqua",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)
        return true
    }
}
