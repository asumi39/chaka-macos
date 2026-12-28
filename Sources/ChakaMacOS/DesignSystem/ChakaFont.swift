import SwiftUI

/// Tight 3-weight typography system (`regular`, `medium`, `semibold`) using macOS
/// semantic text styles where appropriate so scale stays crisp and disciplined.
enum ChakaFont {
    static let display       = Font.system(size: 24, weight: .semibold)
    static let sheetTitle    = Font.system(size: 16, weight: .semibold)
    static let headline      = Font.system(size: 15, weight: .semibold)
    static let kpi           = Font.system(size: 14, weight: .semibold)
    static let body          = Font.system(size: 13, weight: .regular)
    static let bodyMedium    = Font.system(size: 13, weight: .medium)
    static let bodyStrong    = Font.system(size: 13, weight: .semibold)
    static let meta          = Font.system(size: 12, weight: .regular)
    static let metaMedium    = Font.system(size: 12, weight: .medium)
    static let metaStrong    = Font.system(size: 12, weight: .semibold)
    static let caption       = Font.system(size: 11, weight: .regular)
    static let captionStrong = Font.system(size: 11, weight: .medium)
}
