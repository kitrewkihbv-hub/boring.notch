import AppKit
import SwiftUI

/// A small app switcher, not a list of arbitrary processes. Never request root
/// privileges or use shell commands to kill processes or power off the Mac.
struct IslandSystemPage: View {
    @State private var applications: [NSRunningApplication] = []
    @State private var isSendingPowerRequest = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("System").font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
                Button { confirmPower(restart: true) } label: {
                    Label("Restart", systemImage: "arrow.clockwise")
                }
                Button { confirmPower(restart: false) } label: {
                    Label("Shut down", systemImage: "power")
                }
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.bordered)
            .disabled(isSendingPowerRequest)

            HStack {
                Text("RUNNING APPS").font(.system(size: 9, weight: .semibold)).tracking(0.7).foregroundStyle(.gray)
                Spacer()
                Button("Activity Monitor") { openActivityMonitor() }
                    .font(.system(size: 10)).buttonStyle(.plain).foregroundStyle(.gray)
            }
            if applications.isEmpty {
                Text("No other apps running").font(.system(size: 11)).foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(applications, id: \.processIdentifier) { app in
                            appRow(app)
                        }
                    }
                }
                .scrollIndicators(.automatic)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear(perform: refreshApps)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in refreshApps() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in refreshApps() }
    }

    private func appRow(_ app: NSRunningApplication) -> some View {
        HStack(spacing: 7) {
            if let icon = app.icon {
                Image(nsImage: icon).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: "app").frame(width: 22, height: 22)
            }
            Text(app.localizedName ?? "App")
                .font(.system(size: 11, weight: .medium)).lineLimit(1)
            Spacer(minLength: 0)
            Button("Force Quit") { confirmForceQuit(app) }
                .font(.system(size: 10)).buttonStyle(.bordered)
                .help("Force quit \(app.localizedName ?? "this app")")
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    private func refreshApps() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        applications = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != ownPID
                && $0.bundleIdentifier != "com.apple.finder"
                && !($0.localizedName ?? "").isEmpty
        }.sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }
    }

    private func confirmForceQuit(_ app: NSRunningApplication) {
        let name = app.localizedName ?? "this app"
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Force quit \(name)?"
        alert.informativeText = "Unsaved changes in this app may be lost."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Force Quit")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        // Recheck the exact app instance: it may have exited while the dialog was open.
        guard !app.isTerminated, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.bundleIdentifier != "com.apple.finder" else { refreshApps(); return }
        guard app.forceTerminate() else {
            showFailure("Couldn't force quit \(name). macOS may restrict this action. Use Activity Monitor or the Apple menu's Force Quit instead.")
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            refreshApps()
            if !app.isTerminated {
                showFailure("The request was sent, but \(name) is still running. macOS or the app may have blocked it. Try Activity Monitor or the Apple menu's Force Quit.")
            }
        }
    }

    private func confirmPower(restart: Bool) {
        let action = restart ? "Restart" : "Shut down"
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "\(action) your Mac?"
        alert.informativeText = "Save your work first. macOS may ask for permission or allow apps to cancel the request."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: action)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        isSendingPowerRequest = true
        Task { @MainActor in
            defer { isSendingPowerRequest = false }
            do {
                // System Events performs the normal macOS shutdown sequence.
                // Automation permission is requested by macOS when needed.
                let command = restart ? "restart" : "shut down"
                try await AppleScriptHelper.executeVoid("with timeout of 10 seconds\n tell application \"System Events\" to \(command)\n end timeout")
            } catch {
                showFailure("macOS couldn't complete the \(action.lowercased()) request. Allow Boring Notch to control System Events in System Settings → Privacy & Security → Automation, or use the Apple menu. An open app may also have canceled it.")
            }
        }
    }

    private func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    private func showFailure(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Action not completed"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
