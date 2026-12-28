import AppKit
import ChakaKit
import SwiftUI

/// Native Obsidian Indigo window hosting an optional backend-pushed H5 announcement page.
struct AnnouncementWindowView: View {
    let store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var isLoading = true
    @State private var progress: Double = 0
    @State private var pageTitle = ""
    @State private var loadError: String? = nil
    @State private var reloadTrigger = 0

    private var l10n: L10n { store.l10n }

    private var announcement: AnnouncementInfo? {
        store.activeAnnouncement ?? store.state?.announcement
    }

    private var headerTitle: String {
        if let t = announcement?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            return t
        }
        if !pageTitle.isEmpty {
            return pageTitle
        }
        return l10n.text(.announcementDefaultTitle)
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

                ZStack(alignment: .leading) {
                    ChakaDivider()
                    if isLoading {
                        GeometryReader { geo in
                            Rectangle()
                                .fill(ChakaTheme.cobalt)
                                .frame(width: max(24, geo.size.width * min(1.0, max(0.05, progress))), height: 2)
                        }
                        .frame(height: 2)
                    }
                }

                ZStack {
                    if let ann = announcement, let url = ann.validURL {
                        ChakaWebView(
                            url: url,
                            appVersion: store.appVersion,
                            locale: store.locale,
                            reloadTrigger: reloadTrigger,
                            isLoading: $isLoading,
                            progress: $progress,
                            pageTitle: $pageTitle,
                            loadError: $loadError,
                            onDeepLink: { deepURL in
                                Task { await store.handleOpenURL(deepURL) }
                            },
                            onClose: {
                                dismissCurrent()
                            }
                        )
                        .opacity(loadError == nil ? 1 : 0)

                        if isLoading && pageTitle.isEmpty && loadError == nil {
                            ProgressView()
                                .controlSize(.small)
                                .tint(ChakaTheme.muted)
                        }

                        if let err = loadError {
                            errorFallback(err)
                        }
                    } else {
                        errorFallback(l10n.text(.failedToLoadPage))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ChakaTheme.canvas)

                if announcement?.dismissible ?? true {
                    ChakaDivider()
                    HStack {
                        Spacer()
                        Button(l10n.text(.gotIt)) {
                            dismissCurrent()
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(.horizontal, ChakaTheme.pageMargin)
                    .frame(height: 46)
                }
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            NSApp.activate(ignoringOtherApps: true)
        }
        .onDisappear {
            if let ann = announcement {
                store.dismissAnnouncement(ann)
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Text(headerTitle)
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button(l10n.text(.reloadPage), systemImage: "arrow.clockwise") {
                loadError = nil
                reloadTrigger += 1
            }
            .labelStyle(.iconOnly)
            .font(ChakaFont.captionStrong)
            .buttonStyle(ChakaIconButtonStyle(size: 24))
            .help(l10n.text(.reloadPage))

            if let url = announcement?.validURL {
                Button(l10n.text(.openInBrowser), systemImage: "arrow.up.right.square") {
                    NSWorkspace.shared.open(url)
                }
                .labelStyle(.iconOnly)
                .font(ChakaFont.captionStrong)
                .buttonStyle(ChakaIconButtonStyle(size: 24))
                .help(l10n.text(.openInBrowser))
            }
        }
    }

    private func errorFallback(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(ChakaTheme.muted)
            Text(l10n.text(.failedToLoadPage))
                .font(ChakaFont.bodyStrong)
                .foregroundStyle(ChakaTheme.porcelain)
            Text(message)
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.faint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button(l10n.text(.retry)) {
                loadError = nil
                reloadTrigger += 1
            }
            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ChakaTheme.canvas)
    }

    private func dismissCurrent() {
        if let ann = announcement {
            store.dismissAnnouncement(ann)
        }
        dismiss()
    }
}
