import Foundation
import Security

/// Selects which privileged helper lifecycle backend should manage TUN routing.
public enum KernelHelperBackend: Equatable, Sendable {
    case smAppService
    case legacyHelper
}

/// Resolves dynamic bundle, helper, and code-signing identity at runtime without
/// hardcoding private bundle prefixes in public source code.
public enum AppIdentity {
    public static let defaultBundleID = "xyz.asumi.chaka"

    public static func resolveBundleID(bundleURL: URL, infoBundleID: String?) -> String {
        guard bundleURL.pathExtension.lowercased() == "app",
              let raw = infoBundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return defaultBundleID
        }
        return raw
    }

    public static var bundleID: String {
        resolveBundleID(
            bundleURL: Bundle.main.bundleURL,
            infoBundleID: Bundle.main.bundleIdentifier
        )
    }

    public static var kernelHelperLabel: String {
        "\(bundleID).kernel"
    }

    public static var kernelHelperPlistName: String {
        "\(bundleID).kernel.plist"
    }

    public static var launchAgentLabel: String {
        "\(bundleID).login"
    }

    public static func bundledKernelHelperPlistURL(
        bundleURL: URL = Bundle.main.bundleURL,
        plistName: String = kernelHelperPlistName
    ) -> URL {
        bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons", isDirectory: true)
            .appendingPathComponent(plistName)
    }

    public static func signingTeamIdentifier(for bundleURL: URL) -> String? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundleURL as CFURL, [], &staticCode) == errSecSuccess,
              let code = staticCode else {
            return nil
        }
        var signingInfo: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code, flags, &signingInfo) == errSecSuccess,
              let dict = signingInfo as? [String: Any],
              let teamID = dict[kSecCodeInfoTeamIdentifier as String] as? String else {
            return nil
        }
        let trimmed = teamID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static var currentTeamIdentifier: String? {
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else {
            return nil
        }
        return signingTeamIdentifier(for: Bundle.main.bundleURL)
    }

    public static var isDeveloperSigned: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app" && currentTeamIdentifier != nil
    }

    public static func selectKernelHelperBackend(
        isDeveloperSigned: Bool,
        hasBundledPlist: Bool,
        forceSMAppService: Bool = false
    ) -> KernelHelperBackend {
        if (isDeveloperSigned || forceSMAppService) && hasBundledPlist {
            return .smAppService
        }
        return .legacyHelper
    }
}
