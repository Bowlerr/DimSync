import Foundation
import Observation
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DimSync", category: "link")

/// Links the keyboard backlight to the display: display at zero means keyboard off, display
/// above zero means the keyboard gets back whatever level it had.
///
/// All policy lives here. It only ever looks at current state (never at event payloads), so
/// duplicate, late or out-of-order notifications are harmless.
@MainActor
@Observable
public final class LinkController {
    public enum UnsupportedReason: Equatable, Sendable {
        /// No built-in backlit keyboard: a desktop Mac, or a laptop without one.
        case noBacklitKeyboard
        /// macOS no longer has the private brightness API this relies on.
        case systemAPIUnavailable
    }

    public enum Status: Equatable, Sendable {
        case unsupported(UnsupportedReason)
        case disabled
        /// Watching; keyboard is under normal macOS control.
        case linked
        /// Display is at zero and the keyboard is being kept off.
        case holdingOff
    }

    /// The display counts as off at or below this. The dimmest lit step is 1/64 ≈ 0.016.
    public static let displayOffThreshold: Float = 0.005
    /// The keyboard counts as lit above this.
    public static let keyboardLitThreshold: Float = 0.005
    /// How long after one of our own commands the keyboard may still be mid-fade and report
    /// an in-between level. The system fade is 500 ms down, 350 ms up.
    public static let settleTime: Duration = .milliseconds(1200)
    /// How many times in a row to re-check that the keyboard really went off before giving
    /// up on timers and relying on change notifications alone.
    public static let maxSettleChecks = 5

    /// Runs `work` once after `delay`.
    public typealias Scheduler = @MainActor (Duration, @escaping @MainActor () -> Void) -> Void

    public private(set) var status: Status = .disabled
    public private(set) var isEnabled: Bool

    public var isSupported: Bool {
        if case .unsupported = status { false } else { true }
    }

    @ObservationIgnored private let display: any DisplayBrightnessSource
    @ObservationIgnored private let keyboard: any KeyboardBacklight
    @ObservationIgnored private let store: any LinkStore
    @ObservationIgnored private let now: @MainActor () -> ContinuousClock.Instant
    @ObservationIgnored private let after: Scheduler

    @ObservationIgnored private var started = false
    @ObservationIgnored private var displayIsOff = false
    @ObservationIgnored private var lastCommand: (target: Float, settledAt: ContinuousClock.Instant)?
    @ObservationIgnored private var settleChecks = 0

    public init(
        display: any DisplayBrightnessSource,
        keyboard: any KeyboardBacklight,
        store: any LinkStore,
        now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now },
        after: @escaping Scheduler = { delay, work in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                work()
            }
        }
    ) {
        self.display = display
        self.keyboard = keyboard
        self.store = store
        self.now = now
        self.after = after
        self.isEnabled = store.isEnabled
    }

    public func start() {
        guard !started else { return }
        if keyboard.support == .missingHardware {
            status = .unsupported(.noBacklitKeyboard)
            return
        }
        guard display.support == .supported, keyboard.support == .supported else {
            log.error("Brightness API unavailable on this macOS")
            status = .unsupported(.systemAPIUnavailable)
            return
        }
        started = true
        display.start { [weak self] level in self?.displayBrightnessChanged(level) }
        keyboard.start { [weak self] in self?.keyboardChanged() }
        if let level = display.brightness {
            displayIsOff = level <= Self.displayOffThreshold
        }
        // Also restores a level left behind by a run that ended without cleaning up.
        apply()
    }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        store.isEnabled = enabled
        apply()
    }

    /// Call after wake, lid open or display reconfiguration.
    public func reconcile() {
        guard started else { return }
        display.refresh()
        if let level = display.brightness {
            displayIsOff = level <= Self.displayOffThreshold
        }
        apply()
    }

    /// Hands the keyboard back to macOS. Call before the app exits.
    public func shutdown() {
        guard started else { return }
        started = false
        display.stop()
        keyboard.stop()
        if let saved = store.savedKeyboardLevel {
            log.notice("Quitting: restoring keyboard to \(saved, format: .fixed(precision: 3))")
            store.savedKeyboardLevel = nil
            keyboard.setBrightness(saved)
        }
    }

    private func displayBrightnessChanged(_ level: Float) {
        displayIsOff = level <= Self.displayOffThreshold
        apply()
    }

    private func keyboardChanged() {
        // Only matters while holding off: macOS or the user relit the keyboard.
        if status == .holdingOff { apply() }
    }

    private func apply() {
        guard started else { return }
        if isEnabled && displayIsOff {
            let level = keyboardLevel()
            if level > Self.keyboardLitThreshold {
                // Lit at dim time, or relit while held: that level is what to restore.
                log.notice("Display off: keyboard was at \(level, format: .fixed(precision: 3)), fading it off")
                store.savedKeyboardLevel = level
                command(0)
                scheduleSettleCheck()
            }
            status = .holdingOff
        } else {
            settleChecks = 0
            if let saved = store.savedKeyboardLevel {
                log.notice("Restoring keyboard to \(saved, format: .fixed(precision: 3))")
                store.savedKeyboardLevel = nil
                command(saved)
            }
            status = isEnabled ? .linked : .disabled
        }
    }

    /// The keyboard level, trusting our own last command while its fade is still running so
    /// an in-between reading is never mistaken for the user's level.
    private func keyboardLevel() -> Float {
        if let lastCommand, now() < lastCommand.settledAt {
            return lastCommand.target
        }
        return keyboard.brightness
    }

    /// A relight that lands inside the settle window is invisible to `keyboardLevel()`, so
    /// look once more when the window closes.
    private func scheduleSettleCheck() {
        guard settleChecks < Self.maxSettleChecks else { return }
        settleChecks += 1
        after(Self.settleTime) { [weak self] in self?.keyboardChanged() }
    }

    private func command(_ level: Float) {
        keyboard.setBrightness(level)
        lastCommand = (level, now() + Self.settleTime)
    }
}
