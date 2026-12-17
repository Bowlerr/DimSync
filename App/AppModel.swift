import AppKit
import DimSyncCore
import Observation
import ServiceManagement

@MainActor
@Observable
final class AppModel {
    static let repositoryURL = URL(string: "https://github.com/Bowlerr/DimSync")!

    let controller = LinkController(
        display: SystemDisplay(),
        keyboard: SystemKeyboard(),
        store: UserDefaultsLinkStore())

    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled
    /// Shown in the menu when macOS refuses the login item.
    private(set) var loginItemProblem: String?

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemProblem = nil
        } catch {
            loginItemProblem = "Login item: \(error.localizedDescription)"
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    func showAbout() {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: centered,
        ]
        let credits = NSMutableAttributedString(
            string: "Your keyboard light follows your screen.\n", attributes: attributes)
        credits.append(NSAttributedString(
            string: "github.com/Bowlerr/DimSync",
            attributes: attributes.merging([.link: Self.repositoryURL]) { _, new in new }))

        // A menu-bar app is never frontmost on its own, so the panel would open behind.
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var signalSources: [any DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.controller.start()

        // Brightness can change while asleep or while the lid is shut, with no notification.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(reconcile), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(reconcile),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // `kill` and Ctrl-C skip applicationWillTerminate unless routed through terminate.
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Never leave the keyboard dark after we're gone.
        model.controller.shutdown()
    }

    @objc private func reconcile() {
        model.controller.reconcile()
    }
}
