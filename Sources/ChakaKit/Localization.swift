import Foundation

/// Resolved UI locale supported across Chaka clients.
public enum ResolvedLocale: String, CaseIterable, Sendable {
    case en
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
}

/// User-selectable language preference (persisted locally).
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case en = "en"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"

    public var id: String { rawValue }

    /// Resolves the active locale from the user's choice or preferred system languages.
    public func resolve(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLocale {
        switch self {
        case .en: return .en
        case .zhHans: return .zhHans
        case .zhHant: return .zhHant
        case .system:
            for raw in preferredLanguages {
                let tag = raw.lowercased().replacingOccurrences(of: "_", with: "-")
                if tag.hasPrefix("zh-hant")
                    || tag.hasPrefix("zh-tw")
                    || tag.hasPrefix("zh-hk")
                    || tag.hasPrefix("zh-mo") {
                    return .zhHant
                }
                if tag == "zh" || tag.hasPrefix("zh-hans") || tag.hasPrefix("zh-cn") || tag.hasPrefix("zh-sg") || tag.hasPrefix("zh-") {
                    return .zhHans
                }
                if tag == "en" || tag.hasPrefix("en-") {
                    return .en
                }
            }
            return .en
        }
    }

    /// Always renders language names in their own script; "Follow System" follows the active locale.
    public func nativeLabel(in locale: ResolvedLocale) -> String {
        switch self {
        case .system: return L10n(locale: locale).text(.langFollowSystem)
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        }
    }
}

/// Lightweight, reactive trilingual localization bundle with compile-time key safety.
public struct L10n: Sendable {
    public let locale: ResolvedLocale

    public init(locale: ResolvedLocale) {
        self.locale = locale
    }

    public enum Key: String, CaseIterable, Sendable {
        // Common actions & states
        case connect
        case disconnect
        case connected
        case disconnected
        case connecting
        case offline
        case protected
        case waitingForService
        case clickToConnect
        case retry
        case cancel
        case add
        case done
        case removeEllipsis
        case remove
        case enable
        case off
        case timeout
        case unknown
        case unlimited

        // Top bar & commands
        case accountA11y
        case openWindow
        case openMainWindow
        case settings
        case settingsEllipsis
        case settingsHelp
        case quitChaka
        case menuConnection
        case menuSmartMode
        case menuGlobalMode
        case menuRefreshUsage
        case menuLanguage

        // Bootstrap
        case startingChaka
        case couldNotReachService

        // Hero / Control deck
        case heroConnectHelp
        case heroDisconnectHelp
        case heroConnectHint
        case heroDisconnectHint

        // Quota & 14-day activity
        case refreshUsage
        case refreshUsageHelp
        case monthlyQuotaUsed
        case thisMonth
        case expiresPrefix
        case peakPrefix
        case noUsageYet
        case noData
        case traffic14dA11y
        case peakDailyUsageA11y
        case noRecentUsage

        // Tailnet
        case tailnet
        case tailnetNoneConnected
        case addTailnetProfileHelp
        case addTailnetTitle
        case tailnetOAuthSubtitle
        case systemTailscale
        case tailnetNeedsAuthHelp
        case authorizeInBrowser
        case copyIPFormat
        case removeTailnetConfirmTitle
        case removeTailnetConfirmBody
        case fieldName
        case fieldNameOptionalPlaceholder
        case fieldHostname
        case fieldHostnamePlaceholder
        case fieldAuthKey
        case fieldAuthKeyPlaceholder
        case fieldExitNode
        case fieldExitNodePlaceholder
        case acceptSubnetRoutes
        case advancedOptions
        case signInWithTailscale
        case waitingForTailscaleSignIn
        case waitingForTailscaleSignInBody
        case openBrowser
        case copyLink
        case copied
        case cancelSignIn
        case tailnetRequiresDaemonUpdate
        case tailnetNameRequiredForKey

        // Lines
        case lines
        case ping
        case pingHelp
        case noLinesAvailable
        case refreshToSyncLines
        case enhancedEncryption
        case encrypted
        case copyLineName

        // Error strip & footer
        case dismissError
        case smart
        case global
        case smartModeHelp
        case globalModeHelp
        case systemProxy
        case tun
        case tunSwitchToSystemHelp
        case tunSwitchToTunHelp
        case tunEnableAdminHelp
        case tunModeActiveA11y
        case systemModeActiveA11y
        case tunRequiresDesktop

        // Sign-in
        case signInSubtitle
        case signInFieldLabel
        case signInPlaceholder
        case paste
        case pasteHelp
        case continueAction
        case signInInviteHint

        // Settings
        case language
        case langFollowSystem
        case connectionCheck
        case check
        case checkFailed
        case direct
        case copyIP
        case allAppRouting
        case active
        case needsAdminApproval
        case account
        case signedOut
        case signOutEllipsis
        case signOut
        case service
        case details
        case detailsExpanded
        case detailsCollapsed
        case core
        case mode
        case protocolLabel
        case signOutConfirmTitle
        case signOutConfirmBody
        case removeTunConfirmTitle
        case removeTunConfirmBody

        // Software update
        case softwareUpdate
        case updateAvailableTitle
        case updateRequiredTitle
        case updateRequiredBody
        case downloadUpdate
        case dismiss
        case checkForUpdates
        case checking
        case upToDate
        case updateAvailableBadge
        case updateRequiredBadge
        case updateNotConfigured
        case autoCheckUpdates
        case versionLabel
        case launchAtLogin
        case silentLaunch
        case silentLaunchSubtitle
        case autoSync
        case syncEveryHours
        case syncEveryMinutes
        case settingsTabGeneral
        case settingsTabNetwork
        case settingsTabUpdates
        case settingsTabAccount
        case launchAtLoginSubtitle
        case manageTailnets
        case tailnetEmptySettings
        case releaseNotes
        case copyInfo
        case openSignIn
        case signedOutSettingsPrompt
        case appVersionLabel
        case clearInput
        case appearanceSection
        case startupSection
        case announcementDefaultTitle
        case gotIt
        case openInBrowser
        case reloadPage
        case failedToLoadPage
        case helperOutdatedBanner
        case helperLegacyBanner
        case helperIncompatibleBanner
        case updateService
        case helperUpdateAvailable
        case helperUpgradeNeeded
        case autoInstallUpdates
        case autoInstallUpdatesSubtitle
        case updateNow
        case restartToUpdate
        case downloadingUpdate
        case verifyingUpdate
        case installingUpdate
        case updateReadyToRestart
        case helperCoreLabel
        case adminPromptInstallHelper
        case adminPromptUninstallHelper
        case adminAuthCanceled
        case adminAuthDenied
        case adminAuthTimedOut
        case adminAuthUnavailable
        case helperApprovalRequiredBadge
        case helperApprovalRequiredBanner
        case openLoginItemsSettings
        case helperApprovalNeededSubtitle
        case helperMigrationPrompt

        // Debug Console
        case debugConsoleTitle
        case debugLive
        case debugPaused
        case debugPause
        case debugResume
        case debugClear
        case debugCopyLogs
        case debugCopied
        case debugSearchPlaceholder
        case debugAllLevels
        case debugAllSources
        case debugLogLevel
        case debugNoLogs

        // Regions & protocol subtitles
        case regionUSDirect
        case regionJPDirect
        case regionJPResidential
        case regionCFRelay
        case regionOther
        case subFastUDP
        case subTLSCamouflage
        case subCDNRelay
        case subHTTP3Relay
        case tagRelay
        case tagResidential
    }

    public func text(_ key: Key) -> String {
        Self.table(for: locale)[key] ?? Self.enTable[key] ?? key.rawValue
    }

    /// Replaces sequential `%@` placeholders with provided arguments.
    public func format(_ key: Key, _ args: String...) -> String {
        var result = text(key)
        for arg in args {
            if let range = result.range(of: "%@") {
                result.replaceSubrange(range, with: arg)
            }
        }
        return result
    }

    public func groupLabel(id: String, fallback: String) -> String {
        switch id {
        case "us_direct": return text(.regionUSDirect)
        case "jp_direct": return text(.regionJPDirect)
        case "jp_residential": return text(.regionJPResidential)
        case "cf_relay": return text(.regionCFRelay)
        case "other": return text(.regionOther)
        default: return fallback
        }
    }

    public func nodeSubtitle(protocol proto: String?, cleanSubtitle: String) -> String {
        switch proto?.lowercased() {
        case "hysteria2": return text(.subFastUDP)
        case "vless-reality": return text(.subTLSCamouflage)
        case "vless-grpc": return text(.subCDNRelay)
        case "vless-xhttp": return text(.subHTTP3Relay)
        default: return cleanSubtitle
        }
    }

    public func compactTag(_ raw: String?) -> String? {
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "relay": return text(.tagRelay)
        case "residential": return text(.tagResidential)
        default: return raw
        }
    }

    public static func table(for locale: ResolvedLocale) -> [Key: String] {
        switch locale {
        case .en: return enTable
        case .zhHans: return zhHansTable
        case .zhHant: return zhHantTable
        }
    }

    // MARK: - English

    static let enTable: [Key: String] = [
        .connect: "Connect",
        .disconnect: "Disconnect",
        .connected: "Connected",
        .disconnected: "Disconnected",
        .connecting: "Connecting",
        .offline: "Offline",
        .protected: "Protected",
        .waitingForService: "Waiting for service",
        .clickToConnect: "Click to connect",
        .retry: "Retry",
        .cancel: "Cancel",
        .add: "Add",
        .done: "Done",
        .removeEllipsis: "Remove…",
        .remove: "Remove",
        .enable: "Enable",
        .off: "Off",
        .timeout: "Timeout",
        .unknown: "Unknown",
        .unlimited: "Unlimited",

        .accountA11y: "Account %@",
        .openWindow: "Open window",
        .openMainWindow: "Open main window",
        .settings: "Settings",
        .settingsEllipsis: "Settings…",
        .settingsHelp: "Settings (⌘,)",
        .quitChaka: "Quit Chaka",
        .menuConnection: "Connection",
        .menuSmartMode: "Smart Mode",
        .menuGlobalMode: "Global Mode",
        .menuRefreshUsage: "Refresh Usage",
        .menuLanguage: "Language",

        .startingChaka: "Starting Chaka",
        .couldNotReachService: "Could not reach service",

        .heroConnectHelp: "Connect (⌘P)",
        .heroDisconnectHelp: "Disconnect (⌘.)",
        .heroConnectHint: "Starts proxy protection",
        .heroDisconnectHint: "Stops proxy protection",

        .refreshUsage: "Refresh usage",
        .refreshUsageHelp: "Refresh usage (⌘R)",
        .monthlyQuotaUsed: "Monthly quota used",
        .thisMonth: "This month",
        .expiresPrefix: "Expires %@",
        .peakPrefix: "Peak %@",
        .noUsageYet: "No usage yet",
        .noData: "No data",
        .traffic14dA11y: "14-day traffic activity",
        .peakDailyUsageA11y: "Peak daily usage %@",
        .noRecentUsage: "No recent usage",

        .tailnet: "Tailnet",
        .tailnetNoneConnected: "None connected",
        .addTailnetProfileHelp: "Add a tailnet profile",
        .addTailnetTitle: "Add Tailnet",
        .tailnetOAuthSubtitle: "Sign in with your official Tailscale account in the browser.",
        .systemTailscale: "System Tailscale",
        .tailnetNeedsAuthHelp: "Sign-in required. Click to open browser.",
        .authorizeInBrowser: "Authorize in Browser",
        .copyIPFormat: "Copy IP (%@)",
        .removeTailnetConfirmTitle: "Remove “%@”?",
        .removeTailnetConfirmBody: "This removes the saved tailnet configuration from Chaka.",
        .fieldName: "Name",
        .fieldNameOptionalPlaceholder: "Personal or Work (optional)",
        .fieldHostname: "Hostname",
        .fieldHostnamePlaceholder: "chaka-mac (optional)",
        .fieldAuthKey: "Auth key",
        .fieldAuthKeyPlaceholder: "tskey-auth-… (optional)",
        .fieldExitNode: "Exit node",
        .fieldExitNodePlaceholder: "IP or node name (optional)",
        .acceptSubnetRoutes: "Accept subnet routes",
        .advancedOptions: "Advanced",
        .signInWithTailscale: "Sign in with Tailscale",
        .waitingForTailscaleSignIn: "Waiting for Tailscale sign-in…",
        .waitingForTailscaleSignInBody: "Finish signing in using your browser. Chaka will connect automatically.",
        .openBrowser: "Open Browser",
        .copyLink: "Copy Link",
        .copied: "Copied",
        .cancelSignIn: "Cancel Sign-In",
        .tailnetRequiresDaemonUpdate: "Re-enable All-app routing in Settings to update the background service for Tailscale browser sign-in.",
        .tailnetNameRequiredForKey: "Enter a name when using an auth key.",

        .lines: "Lines",
        .ping: "Ping",
        .pingHelp: "Measure latency to all lines",
        .noLinesAvailable: "No lines available",
        .refreshToSyncLines: "Refresh your account to sync available lines.",
        .enhancedEncryption: "Enhanced encryption",
        .encrypted: "Encrypted",
        .copyLineName: "Copy Line Name",

        .dismissError: "Dismiss error",
        .smart: "Smart",
        .global: "Global",
        .smartModeHelp: "Route by smart rules (⌘1)",
        .globalModeHelp: "Route all traffic (⌘2)",
        .systemProxy: "System",
        .tun: "TUN",
        .tunSwitchToSystemHelp: "Switch to System Proxy mode",
        .tunSwitchToTunHelp: "Switch to all-app routing",
        .tunEnableAdminHelp: "Enable all-app routing (one-time admin approval)",
        .tunModeActiveA11y: "All-app routing active",
        .systemModeActiveA11y: "System Proxy mode active",
        .tunRequiresDesktop: "All-app routing requires the desktop service",

        .signInSubtitle: "Paste your personal link to sign in",
        .signInFieldLabel: "Access link",
        .signInPlaceholder: "https://…/sub/…",
        .paste: "Paste",
        .pasteHelp: "Paste from clipboard",
        .continueAction: "Continue",
        .signInInviteHint: "Or open your invite page for one-click sign-in.",

        .language: "Language",
        .langFollowSystem: "Follow System",
        .connectionCheck: "Connection check",
        .check: "Check",
        .checkFailed: "Check failed",
        .direct: "Direct",
        .copyIP: "Copy IP address",
        .allAppRouting: "All-app routing",
        .active: "Active",
        .needsAdminApproval: "Needs one-time admin approval",
        .account: "Account",
        .signedOut: "Signed out",
        .signOutEllipsis: "Sign Out…",
        .signOut: "Sign Out",
        .service: "Service",
        .details: "Details",
        .detailsExpanded: "Expanded",
        .detailsCollapsed: "Collapsed",
        .core: "Core",
        .mode: "Mode",
        .protocolLabel: "Protocol",
        .signOutConfirmTitle: "Sign out of %@?",
        .signOutConfirmBody: "You will need your personal access pass to sign back in.",
        .removeTunConfirmTitle: "Remove all-app routing service?",
        .removeTunConfirmBody: "Chaka will switch back to System Proxy mode.",

        .softwareUpdate: "Software update",
        .updateAvailableTitle: "Update available (%@)",
        .updateRequiredTitle: "Update required (%@+)",
        .updateRequiredBody: "Please install the latest version to keep using Chaka.",
        .downloadUpdate: "Download",
        .dismiss: "Dismiss",
        .checkForUpdates: "Check",
        .checking: "Checking…",
        .upToDate: "Up to date",
        .updateAvailableBadge: "%@ available",
        .updateRequiredBadge: "Requires %@+",
        .updateNotConfigured: "No update source configured",
        .autoCheckUpdates: "Check automatically",
        .versionLabel: "Version %@",
        .launchAtLogin: "Launch at login",
        .silentLaunch: "Start silently",
        .silentLaunchSubtitle: "Open in the menu bar without showing a window",
        .autoSync: "Auto-sync",
        .syncEveryHours: "Every %@h",
        .syncEveryMinutes: "Every %@m",
        .settingsTabGeneral: "General",
        .settingsTabNetwork: "Network",
        .settingsTabUpdates: "Updates",
        .settingsTabAccount: "Account",
        .launchAtLoginSubtitle: "Automatically open Chaka when you sign in to macOS",
        .manageTailnets: "Manage Tailnets",
        .tailnetEmptySettings: "No Tailnets configured yet.",
        .releaseNotes: "Release notes",
        .copyInfo: "Copy info",
        .openSignIn: "Open Sign In",
        .signedOutSettingsPrompt: "Sign in with your personal access link to sync lines and usage.",
        .appVersionLabel: "App",
        .clearInput: "Clear",
        .appearanceSection: "Appearance",
        .startupSection: "Startup",
        .announcementDefaultTitle: "Notice",
        .gotIt: "Got it",
        .openInBrowser: "Open in Browser",
        .reloadPage: "Reload",
        .failedToLoadPage: "Unable to load page",
        .helperOutdatedBanner: "Network service update available",
        .helperLegacyBanner: "Network service needs upgrade for decoupled mode",
        .helperIncompatibleBanner: "Network service is incompatible with this version",
        .updateService: "Update Service",
        .helperUpdateAvailable: "Update available",
        .helperUpgradeNeeded: "Upgrade needed",
        .autoInstallUpdates: "Auto-download updates",
        .autoInstallUpdatesSubtitle: "Verify and prepare updates in the background",
        .updateNow: "Update Now",
        .restartToUpdate: "Restart to Update",
        .downloadingUpdate: "Downloading update… %@",
        .verifyingUpdate: "Verifying update…",
        .installingUpdate: "Preparing restart…",
        .updateReadyToRestart: "Version %@ is ready to install.",
        .helperCoreLabel: "Helper core %@",
        .adminPromptInstallHelper: "Chaka needs administrator permission to install its network routing service.",
        .adminPromptUninstallHelper: "Chaka needs administrator permission to remove its network routing service.",
        .adminAuthCanceled: "Administrator authorization was canceled.",
        .adminAuthDenied: "Administrator authorization was denied.",
        .adminAuthTimedOut: "Administrator authorization timed out. Please try again.",
        .adminAuthUnavailable: "Administrator prompt could not be displayed.",
        .helperApprovalRequiredBadge: "Approval needed",
        .helperApprovalRequiredBanner: "Allow Chaka in System Settings → Login Items & Extensions to enable all-app routing.",
        .openLoginItemsSettings: "Open Login Items",
        .helperApprovalNeededSubtitle: "Approve the background item in System Settings to finish enabling TUN routing.",
        .helperMigrationPrompt: "Chaka needs administrator permission once to migrate its legacy network routing service.",

        .debugConsoleTitle: "Debug Console",
        .debugLive: "Live",
        .debugPaused: "Paused",
        .debugPause: "Pause",
        .debugResume: "Resume",
        .debugClear: "Clear",
        .debugCopyLogs: "Copy",
        .debugCopied: "Copied",
        .debugSearchPlaceholder: "Filter logs…",
        .debugAllLevels: "All",
        .debugAllSources: "All sources",
        .debugLogLevel: "Core level",
        .debugNoLogs: "No log entries yet",

        .regionUSDirect: "United States",
        .regionJPDirect: "Japan",
        .regionJPResidential: "Japan Residential",
        .regionCFRelay: "CDN Relay",
        .regionOther: "Other",
        .subFastUDP: "Fast UDP",
        .subTLSCamouflage: "TLS Camouflage",
        .subCDNRelay: "CDN Relay",
        .subHTTP3Relay: "HTTP/3 Relay",
        .tagRelay: "Relay",
        .tagResidential: "Residential",
    ]

    // MARK: - Simplified Chinese

    static let zhHansTable: [Key: String] = [
        .connect: "连接",
        .disconnect: "断开",
        .connected: "已连接",
        .disconnected: "未连接",
        .connecting: "正在连接",
        .offline: "离线",
        .protected: "已保护",
        .waitingForService: "正在等待服务",
        .clickToConnect: "点击连接",
        .retry: "重试",
        .cancel: "取消",
        .add: "添加",
        .done: "完成",
        .removeEllipsis: "移除…",
        .remove: "移除",
        .enable: "启用",
        .off: "关闭",
        .timeout: "超时",
        .unknown: "未知",
        .unlimited: "不限额",

        .accountA11y: "账号 %@",
        .openWindow: "打开窗口",
        .openMainWindow: "打开主窗口",
        .settings: "设置",
        .settingsEllipsis: "设置…",
        .settingsHelp: "设置 (⌘,)",
        .quitChaka: "退出 Chaka",
        .menuConnection: "连接",
        .menuSmartMode: "智能模式",
        .menuGlobalMode: "全局模式",
        .menuRefreshUsage: "刷新用量",
        .menuLanguage: "语言",

        .startingChaka: "正在启动 Chaka",
        .couldNotReachService: "无法连接后台服务",

        .heroConnectHelp: "连接 (⌘P)",
        .heroDisconnectHelp: "断开 (⌘.)",
        .heroConnectHint: "开启代理保护",
        .heroDisconnectHint: "停止代理保护",

        .refreshUsage: "刷新用量",
        .refreshUsageHelp: "刷新用量 (⌘R)",
        .monthlyQuotaUsed: "本月已用流量",
        .thisMonth: "本月",
        .expiresPrefix: "到期 %@",
        .peakPrefix: "峰值 %@",
        .noUsageYet: "暂无用量",
        .noData: "暂无数据",
        .traffic14dA11y: "近 14 天流量趋势",
        .peakDailyUsageA11y: "单日峰值 %@",
        .noRecentUsage: "近期无流量",

        .tailnet: "Tailnet",
        .tailnetNoneConnected: "未连接",
        .addTailnetProfileHelp: "添加 Tailnet 配置",
        .addTailnetTitle: "添加 Tailnet",
        .tailnetOAuthSubtitle: "在浏览器中登录官方 Tailscale 账号。",
        .systemTailscale: "系统 Tailscale",
        .tailnetNeedsAuthHelp: "需要授权登录，点击打开浏览器",
        .authorizeInBrowser: "在浏览器中授权",
        .copyIPFormat: "复制 IP (%@)",
        .removeTailnetConfirmTitle: "移除「%@」？",
        .removeTailnetConfirmBody: "这将从 Chaka 中删除已保存的 Tailnet 配置。",
        .fieldName: "名称",
        .fieldNameOptionalPlaceholder: "个人或工作（可选）",
        .fieldHostname: "主机名",
        .fieldHostnamePlaceholder: "chaka-mac（可选）",
        .fieldAuthKey: "授权密钥",
        .fieldAuthKeyPlaceholder: "tskey-auth-…（可选）",
        .fieldExitNode: "出口节点",
        .fieldExitNodePlaceholder: "IP 或节点名（可选）",
        .acceptSubnetRoutes: "接收子网路由",
        .advancedOptions: "高级选项",
        .signInWithTailscale: "使用 Tailscale 登录",
        .waitingForTailscaleSignIn: "正在等待 Tailscale 登录…",
        .waitingForTailscaleSignInBody: "请在浏览器中完成授权，Chaka 会自动连接。",
        .openBrowser: "打开浏览器",
        .copyLink: "复制链接",
        .copied: "已复制",
        .cancelSignIn: "取消登录",
        .tailnetRequiresDaemonUpdate: "请在设置中重新启用“全局应用接管”以更新后台服务后使用 Tailscale 浏览器登录。",
        .tailnetNameRequiredForKey: "使用授权密钥时请填写名称。",

        .lines: "线路",
        .ping: "测速",
        .pingHelp: "测量所有线路延迟",
        .noLinesAvailable: "暂无可用线路",
        .refreshToSyncLines: "请刷新账号以同步可用线路。",
        .enhancedEncryption: "增强加密",
        .encrypted: "已加密",
        .copyLineName: "复制线路名称",

        .dismissError: "关闭错误提示",
        .smart: "智能",
        .global: "全局",
        .smartModeHelp: "按规则智能分流 (⌘1)",
        .globalModeHelp: "全部流量走代理 (⌘2)",
        .systemProxy: "系统",
        .tun: "TUN",
        .tunSwitchToSystemHelp: "切换到系统代理模式",
        .tunSwitchToTunHelp: "切换到全局应用接管",
        .tunEnableAdminHelp: "启用全局应用接管（需一次管理员授权）",
        .tunModeActiveA11y: "当前为全局应用接管",
        .systemModeActiveA11y: "当前为系统代理模式",
        .tunRequiresDesktop: "全局应用接管需要桌面后台服务",

        .signInSubtitle: "粘贴你的专属链接以登录",
        .signInFieldLabel: "专属链接",
        .signInPlaceholder: "https://…/sub/…",
        .paste: "粘贴",
        .pasteHelp: "从剪贴板粘贴",
        .continueAction: "继续",
        .signInInviteHint: "或在邀请页点击一键登录即可自动绑定。",

        .language: "语言",
        .langFollowSystem: "跟随系统",
        .connectionCheck: "连通性检测",
        .check: "检测",
        .checkFailed: "检测失败",
        .direct: "直连",
        .copyIP: "复制 IP 地址",
        .allAppRouting: "全局应用接管",
        .active: "已启用",
        .needsAdminApproval: "需要一次管理员授权",
        .account: "账号",
        .signedOut: "未登录",
        .signOutEllipsis: "退出登录…",
        .signOut: "退出登录",
        .service: "服务",
        .details: "详情",
        .detailsExpanded: "已展开",
        .detailsCollapsed: "已收起",
        .core: "内核",
        .mode: "模式",
        .protocolLabel: "协议",
        .signOutConfirmTitle: "退出账号 %@？",
        .signOutConfirmBody: "重新登录需要你的专属访问凭证。",
        .removeTunConfirmTitle: "移除全局应用接管服务？",
        .removeTunConfirmBody: "Chaka 将切回系统代理模式。",

        .softwareUpdate: "软件更新",
        .updateAvailableTitle: "发现新版本 (%@)",
        .updateRequiredTitle: "需要更新 (%@ 及以上)",
        .updateRequiredBody: "请更新至最新版本以继续使用 Chaka。",
        .downloadUpdate: "下载更新",
        .dismiss: "忽略",
        .checkForUpdates: "检查",
        .checking: "检查中…",
        .upToDate: "已是最新",
        .updateAvailableBadge: "可更新至 %@",
        .updateRequiredBadge: "最低要求 %@",
        .updateNotConfigured: "未配置更新源",
        .autoCheckUpdates: "自动检查更新",
        .versionLabel: "版本 %@",
        .launchAtLogin: "开机自启",
        .silentLaunch: "静默启动",
        .silentLaunchSubtitle: "启动时最小化到菜单栏，不弹出主窗口",
        .autoSync: "定时同步",
        .syncEveryHours: "每 %@ 小时",
        .syncEveryMinutes: "每 %@ 分钟",
        .settingsTabGeneral: "通用",
        .settingsTabNetwork: "网络",
        .settingsTabUpdates: "更新",
        .settingsTabAccount: "账号",
        .launchAtLoginSubtitle: "登录 macOS 时自动启动 Chaka",
        .manageTailnets: "管理 Tailnet",
        .tailnetEmptySettings: "尚未添加任何 Tailnet。",
        .releaseNotes: "更新说明",
        .copyInfo: "复制信息",
        .openSignIn: "前往登录",
        .signedOutSettingsPrompt: "使用专属访问链接登录后即可同步线路与用量。",
        .appVersionLabel: "客户端",
        .clearInput: "清空",
        .appearanceSection: "外观",
        .startupSection: "启动",
        .announcementDefaultTitle: "公告",
        .gotIt: "知道了",
        .openInBrowser: "在浏览器中打开",
        .reloadPage: "重新加载",
        .failedToLoadPage: "页面加载失败",
        .helperOutdatedBanner: "后台网络服务有可用更新",
        .helperLegacyBanner: "后台网络服务需升级以启用解耦架构",
        .helperIncompatibleBanner: "后台网络服务与当前版本不兼容",
        .updateService: "更新服务",
        .helperUpdateAvailable: "可更新",
        .helperUpgradeNeeded: "需要升级",
        .autoInstallUpdates: "自动下载更新",
        .autoInstallUpdatesSubtitle: "在后台校验并准备更新，重启即可安装",
        .updateNow: "立即更新",
        .restartToUpdate: "重启并更新",
        .downloadingUpdate: "正在下载更新… %@",
        .verifyingUpdate: "正在校验更新…",
        .installingUpdate: "正在准备重启…",
        .updateReadyToRestart: "版本 %@ 已准备就绪，重启即可完成更新。",
        .helperCoreLabel: "服务内核 %@",
        .adminPromptInstallHelper: "Chaka 需要管理员权限以安装网络接管服务。",
        .adminPromptUninstallHelper: "Chaka 需要管理员权限以移除网络接管服务。",
        .adminAuthCanceled: "已取消管理员授权。",
        .adminAuthDenied: "管理员授权被拒绝。",
        .adminAuthTimedOut: "管理员授权超时，请重试。",
        .adminAuthUnavailable: "无法显示管理员授权对话框。",
        .helperApprovalRequiredBadge: "等待批准",
        .helperApprovalRequiredBanner: "请在系统设置 → 登录项与扩展中允许 Chaka，以启用全局应用接管。",
        .openLoginItemsSettings: "打开登录项",
        .helperApprovalNeededSubtitle: "请在系统设置中批准后台项目以完成启用全局接管。",
        .helperMigrationPrompt: "Chaka 需要一次管理员权限以迁移旧版网络接管服务。",

        .debugConsoleTitle: "除错控制台",
        .debugLive: "实时",
        .debugPaused: "已暂停",
        .debugPause: "暂停",
        .debugResume: "继续",
        .debugClear: "清空",
        .debugCopyLogs: "复制",
        .debugCopied: "已复制",
        .debugSearchPlaceholder: "筛选日志…",
        .debugAllLevels: "全部",
        .debugAllSources: "全部来源",
        .debugLogLevel: "内核级别",
        .debugNoLogs: "暂无日志记录",

        .regionUSDirect: "美国",
        .regionJPDirect: "日本",
        .regionJPResidential: "日本家宽",
        .regionCFRelay: "CDN 中转",
        .regionOther: "其他",
        .subFastUDP: "高速 UDP",
        .subTLSCamouflage: "TLS 伪装",
        .subCDNRelay: "CDN 中转",
        .subHTTP3Relay: "HTTP/3 中转",
        .tagRelay: "中转",
        .tagResidential: "家宽",
    ]

    // MARK: - Traditional Chinese

    static let zhHantTable: [Key: String] = [
        .connect: "連線",
        .disconnect: "中斷",
        .connected: "已連線",
        .disconnected: "未連線",
        .connecting: "正在連線",
        .offline: "離線",
        .protected: "已保護",
        .waitingForService: "正在等待服務",
        .clickToConnect: "點擊連線",
        .retry: "重試",
        .cancel: "取消",
        .add: "新增",
        .done: "完成",
        .removeEllipsis: "移除…",
        .remove: "移除",
        .enable: "啟用",
        .off: "關閉",
        .timeout: "逾時",
        .unknown: "未知",
        .unlimited: "無限額",

        .accountA11y: "帳號 %@",
        .openWindow: "開啟視窗",
        .openMainWindow: "開啟主視窗",
        .settings: "設定",
        .settingsEllipsis: "設定…",
        .settingsHelp: "設定 (⌘,)",
        .quitChaka: "結束 Chaka",
        .menuConnection: "連線",
        .menuSmartMode: "智慧模式",
        .menuGlobalMode: "全域模式",
        .menuRefreshUsage: "重新整理用量",
        .menuLanguage: "語言",

        .startingChaka: "正在啟動 Chaka",
        .couldNotReachService: "無法連線後台服務",

        .heroConnectHelp: "連線 (⌘P)",
        .heroDisconnectHelp: "中斷 (⌘.)",
        .heroConnectHint: "開啟代理保護",
        .heroDisconnectHint: "停止代理保護",

        .refreshUsage: "重新整理用量",
        .refreshUsageHelp: "重新整理用量 (⌘R)",
        .monthlyQuotaUsed: "本月已用流量",
        .thisMonth: "本月",
        .expiresPrefix: "到期 %@",
        .peakPrefix: "峰值 %@",
        .noUsageYet: "暫無用量",
        .noData: "暫無資料",
        .traffic14dA11y: "近 14 天流量趨勢",
        .peakDailyUsageA11y: "單日峰值 %@",
        .noRecentUsage: "近期無流量",

        .tailnet: "Tailnet",
        .tailnetNoneConnected: "未連線",
        .addTailnetProfileHelp: "新增 Tailnet 設定",
        .addTailnetTitle: "新增 Tailnet",
        .tailnetOAuthSubtitle: "在瀏覽器中登入官方 Tailscale 帳號。",
        .systemTailscale: "系統 Tailscale",
        .tailnetNeedsAuthHelp: "需要授權登入，點擊開啟瀏覽器",
        .authorizeInBrowser: "在瀏覽器中授權",
        .copyIPFormat: "複製 IP (%@)",
        .removeTailnetConfirmTitle: "移除「%@」？",
        .removeTailnetConfirmBody: "這將從 Chaka 中刪除已儲存的 Tailnet 設定。",
        .fieldName: "名稱",
        .fieldNameOptionalPlaceholder: "個人或工作（選填）",
        .fieldHostname: "主機名稱",
        .fieldHostnamePlaceholder: "chaka-mac（選填）",
        .fieldAuthKey: "授權金鑰",
        .fieldAuthKeyPlaceholder: "tskey-auth-…（選填）",
        .fieldExitNode: "出口節點",
        .fieldExitNodePlaceholder: "IP 或節點名稱（選填）",
        .acceptSubnetRoutes: "接受子網路路由",
        .advancedOptions: "進階選項",
        .signInWithTailscale: "使用 Tailscale 登入",
        .waitingForTailscaleSignIn: "正在等待 Tailscale 登入…",
        .waitingForTailscaleSignInBody: "請在瀏覽器中完成授權，Chaka 會自動連線。",
        .openBrowser: "開啟瀏覽器",
        .copyLink: "複製連結",
        .copied: "已複製",
        .cancelSignIn: "取消登入",
        .tailnetRequiresDaemonUpdate: "請在設定中重新啟用「全域應用接管」以更新背景服務後使用 Tailscale 瀏覽器登入。",
        .tailnetNameRequiredForKey: "使用授權金鑰時請填寫名稱。",

        .lines: "線路",
        .ping: "測速",
        .pingHelp: "測量所有線路延遲",
        .noLinesAvailable: "暫無可用線路",
        .refreshToSyncLines: "請重新整理帳號以同步可用線路。",
        .enhancedEncryption: "增強加密",
        .encrypted: "已加密",
        .copyLineName: "複製線路名稱",

        .dismissError: "關閉錯誤提示",
        .smart: "智慧",
        .global: "全域",
        .smartModeHelp: "依規則智慧分流 (⌘1)",
        .globalModeHelp: "全部流量走代理 (⌘2)",
        .systemProxy: "系統",
        .tun: "TUN",
        .tunSwitchToSystemHelp: "切換至系統代理模式",
        .tunSwitchToTunHelp: "切換至全域應用接管",
        .tunEnableAdminHelp: "啟用全域應用接管（需一次管理員授權）",
        .tunModeActiveA11y: "目前為全域應用接管",
        .systemModeActiveA11y: "目前為系統代理模式",
        .tunRequiresDesktop: "全域應用接管需要桌面後台服務",

        .signInSubtitle: "貼上你的專屬連結以登入",
        .signInFieldLabel: "專屬連結",
        .signInPlaceholder: "https://…/sub/…",
        .paste: "貼上",
        .pasteHelp: "從剪貼簿貼上",
        .continueAction: "繼續",
        .signInInviteHint: "或在邀請頁點擊一鍵登入即可自動綁定。",

        .language: "語言",
        .langFollowSystem: "跟隨系統",
        .connectionCheck: "連線檢測",
        .check: "檢測",
        .checkFailed: "檢測失敗",
        .direct: "直連",
        .copyIP: "複製 IP 位址",
        .allAppRouting: "全域應用接管",
        .active: "已啟用",
        .needsAdminApproval: "需要一次管理員授權",
        .account: "帳號",
        .signedOut: "未登入",
        .signOutEllipsis: "登出…",
        .signOut: "登出",
        .service: "服務",
        .details: "詳情",
        .detailsExpanded: "已展開",
        .detailsCollapsed: "已收起",
        .core: "核心",
        .mode: "模式",
        .protocolLabel: "協定",
        .signOutConfirmTitle: "登出帳號 %@？",
        .signOutConfirmBody: "重新登入需要你的專屬存取憑證。",
        .removeTunConfirmTitle: "移除全域應用接管服務？",
        .removeTunConfirmBody: "Chaka 將切回系統代理模式。",

        .softwareUpdate: "軟體更新",
        .updateAvailableTitle: "發現新版本 (%@)",
        .updateRequiredTitle: "需要更新 (%@ 以上)",
        .updateRequiredBody: "請更新至最新版本以繼續使用 Chaka。",
        .downloadUpdate: "下載更新",
        .dismiss: "忽略",
        .checkForUpdates: "檢查",
        .checking: "檢查中…",
        .upToDate: "已是最新",
        .updateAvailableBadge: "可更新至 %@",
        .updateRequiredBadge: "最低要求 %@",
        .updateNotConfigured: "未設定更新來源",
        .autoCheckUpdates: "自動檢查更新",
        .versionLabel: "版本 %@",
        .launchAtLogin: "開機自啟",
        .silentLaunch: "靜默啟動",
        .silentLaunchSubtitle: "啟動時最小化到選單列，不彈出主視窗",
        .autoSync: "定時同步",
        .syncEveryHours: "每 %@ 小時",
        .syncEveryMinutes: "每 %@ 分鐘",
        .settingsTabGeneral: "一般",
        .settingsTabNetwork: "網路",
        .settingsTabUpdates: "更新",
        .settingsTabAccount: "帳號",
        .launchAtLoginSubtitle: "登入 macOS 時自動啟動 Chaka",
        .manageTailnets: "管理 Tailnet",
        .tailnetEmptySettings: "尚未新增任何 Tailnet。",
        .releaseNotes: "更新說明",
        .copyInfo: "複製資訊",
        .openSignIn: "前往登入",
        .signedOutSettingsPrompt: "使用專屬存取連結登入後即可同步線路與用量。",
        .appVersionLabel: "用戶端",
        .clearInput: "清除",
        .appearanceSection: "外觀",
        .startupSection: "啟動",
        .announcementDefaultTitle: "公告",
        .gotIt: "知道了",
        .openInBrowser: "在瀏覽器中開啟",
        .reloadPage: "重新載入",
        .failedToLoadPage: "頁面載入失敗",
        .helperOutdatedBanner: "背景網路服務有可用更新",
        .helperLegacyBanner: "背景網路服務需升級以啟用解耦架構",
        .helperIncompatibleBanner: "背景網路服務與目前版本不相容",
        .updateService: "更新服務",
        .helperUpdateAvailable: "可更新",
        .helperUpgradeNeeded: "需要升級",
        .autoInstallUpdates: "自動下載更新",
        .autoInstallUpdatesSubtitle: "在背景校驗並準備更新，重啟即可安裝",
        .updateNow: "立即更新",
        .restartToUpdate: "重啟並更新",
        .downloadingUpdate: "正在下載更新… %@",
        .verifyingUpdate: "正在校驗更新…",
        .installingUpdate: "正在準備重啟…",
        .updateReadyToRestart: "版本 %@ 已準備就緒，重啟即可完成更新。",
        .helperCoreLabel: "服務核心 %@",
        .adminPromptInstallHelper: "Chaka 需要管理員權限以安裝網路接管服務。",
        .adminPromptUninstallHelper: "Chaka 需要管理員權限以移除網路接管服務。",
        .adminAuthCanceled: "已取消管理員授權。",
        .adminAuthDenied: "管理員授權遭拒絕。",
        .adminAuthTimedOut: "管理員授權逾時，請重試。",
        .adminAuthUnavailable: "無法顯示管理員授權對話框。",
        .helperApprovalRequiredBadge: "等待核准",
        .helperApprovalRequiredBanner: "請在系統設定 → 登入項目與延伸功能中允許 Chaka，以啟用全域應用接管。",
        .openLoginItemsSettings: "開啟登入項目",
        .helperApprovalNeededSubtitle: "請在系統設定中核准背景項目以完成啟用全域接管。",
        .helperMigrationPrompt: "Chaka 需要一次管理員權限以遷移舊版網路接管服務。",

        .debugConsoleTitle: "除錯主控台",
        .debugLive: "即時",
        .debugPaused: "已暫停",
        .debugPause: "暫停",
        .debugResume: "繼續",
        .debugClear: "清除",
        .debugCopyLogs: "複製",
        .debugCopied: "已複製",
        .debugSearchPlaceholder: "篩選日誌…",
        .debugAllLevels: "全部",
        .debugAllSources: "全部來源",
        .debugLogLevel: "核心層級",
        .debugNoLogs: "暫無日誌記錄",

        .regionUSDirect: "美國",
        .regionJPDirect: "日本",
        .regionJPResidential: "日本家寬",
        .regionCFRelay: "CDN 中轉",
        .regionOther: "其他",
        .subFastUDP: "高速 UDP",
        .subTLSCamouflage: "TLS 偽裝",
        .subCDNRelay: "CDN 中轉",
        .subHTTP3Relay: "HTTP/3 中轉",
        .tagRelay: "中轉",
        .tagResidential: "家寬",
    ]
}
