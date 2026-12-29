import Foundation

/// Launch at Login and Silent Launch preferences (disabled before sign-in, auto-enabled after sign-in)
/// and LaunchAgent manager.
public enum LaunchPreferences {
    public static let launchAtLoginKey = "chaka.launchAtLogin"
    public static let silentLaunchKey = "chaka.silentLaunch"
    public static var launchAgentLabel: String { AppIdentity.launchAgentLabel }
    public static let legacyLaunchAgentLabel = "xyz.asumi.chaka.login"

    public static func boolValue(forKey key: String, defaults: UserDefaults = .standard, defaultValue: Bool = false) -> Bool {
        if defaults.object(forKey: key) == nil {
            return defaultValue
        }
        return defaults.bool(forKey: key)
    }

    public static func hasExplicitLaunchAtLogin(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: launchAtLoginKey) != nil
    }

    public static func hasExplicitSilentLaunch(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: silentLaunchKey) != nil
    }

    public static func isLaunchAtLoginEnabled(defaults: UserDefaults = .standard, hasBoundAccount: Bool = false) -> Bool {
        boolValue(forKey: launchAtLoginKey, defaults: defaults, defaultValue: hasBoundAccount)
    }

    public static func isSilentLaunchEnabled(defaults: UserDefaults = .standard, hasBoundAccount: Bool = false) -> Bool {
        boolValue(forKey: silentLaunchKey, defaults: defaults, defaultValue: hasBoundAccount)
    }

    /// Enables Launch at Login and Silent Launch after a successful sign-in only when unset.
    /// Explicit user choices (true or false) are never overwritten.
    @discardableResult
    public static func enablePostSignInDefaultsIfUnset(
        defaults: UserDefaults = .standard,
        allowLaunchAtLogin: Bool = true
    ) -> Bool {
        var changed = false
        if allowLaunchAtLogin && !hasExplicitLaunchAtLogin(defaults: defaults) {
            defaults.set(true, forKey: launchAtLoginKey)
            changed = true
        }
        if !hasExplicitSilentLaunch(defaults: defaults) {
            defaults.set(true, forKey: silentLaunchKey)
            changed = true
        }
        return changed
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

    /// Returns true only when Silent Launch is enabled and an account is already bound on disk.
    /// Ignores `--silent` when unbound or when Silent Launch is disabled so sign-in is always visible.
    public static func shouldStartSilently(
        arguments: [String] = CommandLine.arguments,
        silentLaunchEnabled: Bool,
        hasBoundAccountOnDisk: Bool
    ) -> Bool {
        _ = arguments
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
        if LaunchPreferences.launchAgentLabel != LaunchPreferences.legacyLaunchAgentLabel {
            let legacyURL = agentsDir.appendingPathComponent("\(LaunchPreferences.legacyLaunchAgentLabel).plist")
            if fm.fileExists(atPath: legacyURL.path) {
                try? fm.removeItem(at: legacyURL)
            }
        }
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
