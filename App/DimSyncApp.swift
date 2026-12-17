import AppKit
import DimSyncCore
import SwiftUI

@main
struct DimSyncApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model)
        } label: {
            MenuBarLabel(controller: delegate.model.controller)
        }
    }
}

private struct MenuBarLabel: View {
    let controller: LinkController

    var body: some View {
        icon.accessibilityLabel("DimSync: \(controller.status.summary)")
    }

    /// Both marks are template images, so macOS tints them for light, dark and highlighted
    /// menu bars. The dimmed one carries its own transparency because a menu-bar label
    /// ignores SwiftUI opacity.
    private var icon: Image {
        switch controller.status {
        case .linked: Image("MenuBarIcon")
        case .holdingOff, .disabled: Image("MenuBarIconDimmed")
        case .unsupported: Image(systemName: "exclamationmark.triangle")
        }
    }
}

private struct MenuContent: View {
    let model: AppModel

    var body: some View {
        Text(model.controller.status.summary)
        if let detail = model.controller.status.detail {
            Text(detail)
        }

        Divider()

        Toggle("Enabled", isOn: Binding(
            get: { model.controller.isEnabled },
            set: { model.controller.setEnabled($0) }))
            .disabled(!model.controller.isSupported)

        Toggle("Launch at Login", isOn: Binding(
            get: { model.launchesAtLogin },
            set: { model.setLaunchesAtLogin($0) }))

        if let problem = model.loginItemProblem {
            Text(problem)
        }

        Divider()

        Button("About DimSync") { model.showAbout() }
        Button("Quit DimSync") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

extension LinkController.Status {
    var summary: String {
        switch self {
        case .linked: "Linked to display brightness"
        case .holdingOff: "Display off — keyboard light held off"
        case .disabled: "Paused"
        case .unsupported: "Not supported on this Mac"
        }
    }

    /// One line saying why, when there's something the user can't see for themselves.
    var detail: String? {
        switch self {
        case .unsupported(.noBacklitKeyboard):
            "No built-in backlit keyboard found."
        case .unsupported(.systemAPIUnavailable):
            "This macOS version changed the brightness controls DimSync uses."
        case .linked, .holdingOff, .disabled:
            nil
        }
    }
}
