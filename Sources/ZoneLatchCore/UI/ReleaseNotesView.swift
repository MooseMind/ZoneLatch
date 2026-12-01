import AppKit
import SwiftUI

public enum ReleaseNotesMode: Equatable {
    case updateAvailable(AppReleaseInfo)
    case whatsNew(version: String, notes: String)
}

@MainActor
public final class ReleaseNotesWindowController: NSObject, NSWindowDelegate {
    public static let shared = ReleaseNotesWindowController()

    private var window: NSWindow?
    private var pendingWhatsNewVersion: String?

    private override init() {
        super.init()
    }

    public func present(mode: ReleaseNotesMode) {
        window?.close()

        if case .whatsNew(let version, _) = mode {
            pendingWhatsNewVersion = version
        } else {
            pendingWhatsNewVersion = nil
        }

        let view = ReleaseNotesView(
            updateManager: .shared,
            mode: mode,
            onOpenGitHub: { url in
                NSWorkspace.shared.open(url)
            },
            onDismiss: { [weak self] in
                self?.window?.close()
            }
        )

        let hostingController = NSHostingController(rootView: view)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 490, height: 390),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )

        switch mode {
        case .updateAvailable(let release):
            win.title = "ZoneLatch Update — v\(release.version)"
        case .whatsNew(let version, _):
            win.title = "What's New in ZoneLatch v\(version)"
        }

        win.contentViewController = hostingController
        win.setContentSize(NSSize(width: 490, height: 390))
        win.minSize = NSSize(width: 420, height: 320)
        win.level = .floating
        win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        win.center()
        win.isReleasedWhenClosed = false
        win.delegate = self

        self.window = win
        win.orderFrontRegardless()
        win.makeKeyAndOrderFront(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
    }

    public func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow,
           closed === window,
           let version = pendingWhatsNewVersion {
            UpdateChecker.markWhatsNewSeen(version: version)
            pendingWhatsNewVersion = nil
        }
    }
}

public struct ReleaseNotesView: View {
    @ObservedObject var updateManager: UpdateManager
    let mode: ReleaseNotesMode
    let onOpenGitHub: (URL) -> Void
    let onDismiss: () -> Void

    public init(
        updateManager: UpdateManager,
        mode: ReleaseNotesMode,
        onOpenGitHub: @escaping (URL) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.updateManager = updateManager
        self.mode = mode
        self.onOpenGitHub = onOpenGitHub
        self.onDismiss = onDismiss
    }

    private var titleText: String {
        switch mode {
        case .updateAvailable(let release):
            return "ZoneLatch v\(release.version) Available"
        case .whatsNew(let version, _):
            return "What's New in ZoneLatch v\(version)"
        }
    }

    private var subtitleText: String {
        switch mode {
        case .updateAvailable(let release):
            if release.assetDownloadURL != nil {
                return "Ready to install directly or view on GitHub."
            }
            return "Install from source or view release details on GitHub."
        case .whatsNew:
            return "Updated and running on this Mac."
        }
    }

    private var bodyMarkdown: String {
        switch mode {
        case .updateAvailable(let release):
            return release.releaseNotes ?? "View full release details on GitHub."
        case .whatsNew(_, let notes):
            return notes
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: isUpdateMode ? "arrow.down.circle.fill" : "sparkles")
                    .font(.system(size: 24))
                    .foregroundStyle(isUpdateMode ? Color.blue : Color.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: 15, weight: .semibold))
                    Text(subtitleText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(bodyMarkdown.components(separatedBy: .newlines).enumerated()), id: \.offset) { _, rawLine in
                        markdownLineView(rawLine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
            }
            .frame(minHeight: 180, maxHeight: .infinity)

            if isUpdateMode, let statusMsg = updateManager.updateInstallProgress.message {
                HStack(spacing: 8) {
                    if updateManager.updateInstallProgress.isBusy {
                        ProgressView()
                            .controlSize(.mini)
                    } else if case .failed = updateManager.updateInstallProgress {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                    Text(statusMsg)
                        .font(.caption)
                        .foregroundStyle(isInstallFailed ? .red : .secondary)
                        .lineLimit(2)
                }
            }

            Divider()

            HStack(spacing: 8) {
                if case .updateAvailable(let release) = mode {
                    Button("View on GitHub") {
                        onOpenGitHub(release.releaseURL)
                    }
                    .disabled(updateManager.updateInstallProgress.isBusy)

                    Spacer()

                    Button("Later", action: onDismiss)
                        .keyboardShortcut(.cancelAction)
                        .disabled(updateManager.updateInstallProgress.isBusy)

                    if release.canInstallInApp {
                        Button(updateManager.updateInstallProgress.isBusy ? "Installing…" : "Install Update") {
                            updateManager.installAvailableUpdate()
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(updateManager.updateInstallProgress.isBusy)
                    }
                } else {
                    Spacer()
                    Button("Done", action: onDismiss)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(18)
        .frame(minWidth: 490, idealWidth: 490, minHeight: 370, idealHeight: 390)
    }

    private var isUpdateMode: Bool {
        if case .updateAvailable = mode { return true }
        return false
    }

    private var isInstallFailed: Bool {
        if case .failed = updateManager.updateInstallProgress { return true }
        return false
    }

    @ViewBuilder
    private func markdownLineView(_ rawLine: String) -> some View {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 2)
        } else if trimmed.hasPrefix("### ") {
            Text(String(trimmed.dropFirst(4)))
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.top, 4)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            let content = String(trimmed.dropFirst(2))
            HStack(alignment: .top, spacing: 6) {
                Text("•")
                    .foregroundStyle(.secondary)
                formattedText(content)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12.5))
        } else {
            formattedText(trimmed)
                .fixedSize(horizontal: false, vertical: true)
                .font(.system(size: 12.5))
        }
    }

    private func formattedText(_ text: String) -> Text {
        if let attributed = try? AttributedString(markdown: text) {
            return Text(attributed)
        }
        return Text(text)
    }
}
