import Testing
@testable import DimSyncCore

@MainActor
private final class FakeDisplay: DisplayBrightnessSource {
    var support = HardwareSupport.supported
    var brightness: Float? = 1
    var refreshCount = 0
    var isStopped = false
    private var onChange: (@MainActor (Float) -> Void)?

    func start(onChange: @escaping @MainActor (Float) -> Void) { self.onChange = onChange }
    func refresh() { refreshCount += 1 }
    func stop() {
        isStopped = true
        onChange = nil
    }

    /// The user (or macOS) changes the display brightness.
    func change(to level: Float) {
        brightness = level
        onChange?(level)
    }
}

@MainActor
private final class FakeKeyboard: KeyboardBacklight {
    var support = HardwareSupport.supported
    var brightness: Float = 0.6
    var commands: [Float] = []
    /// When false, commands are recorded but the reported level doesn't move (mid-fade, or a
    /// keyboard that ignores us).
    var obeysCommands = true
    var isStopped = false
    private var onChange: (@MainActor () -> Void)?

    func setBrightness(_ level: Float) {
        commands.append(level)
        if obeysCommands { brightness = level }
    }
    func start(onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }
    func stop() {
        isStopped = true
        onChange = nil
    }

    /// macOS or the user changes the backlight behind our back.
    func change(to level: Float) {
        brightness = level
        onChange?()
    }
}

@MainActor
private final class FakeStore: LinkStore {
    var isEnabled = true
    var savedKeyboardLevel: Float?
}

@MainActor
private final class FakeTime {
    private(set) var now = ContinuousClock.now
    private var pending: [(due: ContinuousClock.Instant, work: @MainActor () -> Void)] = []

    var pendingCount: Int { pending.count }

    func schedule(_ delay: Duration, _ work: @escaping @MainActor () -> Void) {
        pending.append((now + delay, work))
    }

    func advance(by duration: Duration) {
        now += duration
        let due = pending.filter { $0.due <= now }
        pending.removeAll { $0.due <= now }
        for item in due { item.work() }
    }
}

@MainActor
private final class Retainer {
    var controller: LinkController?
}

@MainActor
private struct Rig {
    /// The hardware only holds the controller weakly, as in the app, so the rig owns it.
    private let retainer = Retainer()
    let display = FakeDisplay()
    let keyboard = FakeKeyboard()
    let store = FakeStore()
    let time = FakeTime()

    func makeController() -> LinkController {
        LinkController(
            display: display, keyboard: keyboard, store: store,
            now: { [time] in time.now },
            after: { [time] delay, work in time.schedule(delay, work) })
    }

    @discardableResult
    func started() -> LinkController {
        let controller = makeController()
        controller.start()
        retainer.controller = controller
        return controller
    }

    /// Long enough for any fade we started to count as finished.
    func settle() { time.advance(by: LinkController.settleTime + .milliseconds(10)) }
}

@MainActor
@Suite struct LinkControllerTests {
    @Test func screenOffFadesKeyboardOffAndRemembersItsLevel() {
        let rig = Rig()
        let controller = rig.started()
        #expect(controller.status == .linked)

        rig.display.change(to: 0)

        #expect(rig.keyboard.commands == [0])
        #expect(rig.store.savedKeyboardLevel == 0.6)
        #expect(controller.status == .holdingOff)
    }

    @Test func screenOnRestoresThePreviousLevel() {
        let rig = Rig()
        let controller = rig.started()
        rig.display.change(to: 0)
        rig.settle()

        rig.display.change(to: 0.0625)

        #expect(rig.keyboard.commands == [0, 0.6])
        #expect(rig.store.savedKeyboardLevel == nil)
        #expect(controller.status == .linked)
    }

    @Test func dimmingWithoutReachingZeroLeavesKeyboardAlone() {
        let rig = Rig()
        let controller = rig.started()

        rig.display.change(to: 0.5)
        rig.display.change(to: 0.0156)

        #expect(rig.keyboard.commands.isEmpty)
        #expect(controller.status == .linked)
    }

    @Test func keyboardAlreadyOffIsNeitherSavedNorRestored() {
        // Bright room: macOS is suppressing the backlight, so it reads 0.
        let rig = Rig()
        rig.keyboard.brightness = 0
        let controller = rig.started()

        rig.display.change(to: 0)
        #expect(controller.status == .holdingOff)
        rig.display.change(to: 0.5)

        #expect(rig.keyboard.commands.isEmpty)
        #expect(rig.store.savedKeyboardLevel == nil)
    }

    @Test func keyboardLightingUpWhileScreenIsOffIsPutOutAndRestoredLater() {
        // Screen turned off in a bright room, then the room goes dark and macOS lights the keys.
        let rig = Rig()
        rig.keyboard.brightness = 0
        rig.started()
        rig.display.change(to: 0)

        rig.keyboard.change(to: 0.4)

        #expect(rig.keyboard.commands == [0])
        #expect(rig.store.savedKeyboardLevel == 0.4)

        rig.settle()
        rig.display.change(to: 0.5)
        #expect(rig.keyboard.commands == [0, 0.4])
    }

    @Test func relightAfterTheFadeIsPutOutAgainAndBecomesTheLevelToRestore() {
        let rig = Rig()
        rig.started()
        rig.display.change(to: 0)
        rig.settle()

        rig.keyboard.change(to: 0.3)

        #expect(rig.keyboard.commands == [0, 0])
        #expect(rig.store.savedKeyboardLevel == 0.3)
    }

    @Test func relightDuringTheFadeIsCaughtWhenTheFadeSettles() {
        let rig = Rig()
        rig.started()
        rig.display.change(to: 0)

        // Inside the settle window this can't be told apart from our own fade, so it's ignored…
        rig.keyboard.change(to: 0.3)
        #expect(rig.keyboard.commands == [0])

        // …until the window closes.
        rig.settle()
        #expect(rig.keyboard.commands == [0, 0])
        #expect(rig.store.savedKeyboardLevel == 0.3)
    }

    @Test func midFadeReadingsNeverReplaceTheSavedLevel() {
        let rig = Rig()
        rig.started()
        rig.keyboard.obeysCommands = false
        rig.display.change(to: 0)

        // Still fading: reports an in-between level while more zero events arrive.
        rig.keyboard.change(to: 0.25)
        rig.display.change(to: 0)
        rig.display.change(to: 0)

        #expect(rig.keyboard.commands == [0])
        #expect(rig.store.savedKeyboardLevel == 0.6)
    }

    @Test func flappingAroundZeroKeepsTheOriginalLevel() {
        let rig = Rig()
        rig.started()
        rig.keyboard.obeysCommands = false

        rig.display.change(to: 0)
        rig.keyboard.brightness = 0.2  // mid fade-out
        rig.display.change(to: 0.0625)
        rig.keyboard.brightness = 0.3  // mid fade-in
        rig.display.change(to: 0)

        #expect(rig.keyboard.commands == [0, 0.6, 0])
        #expect(rig.store.savedKeyboardLevel == 0.6)
    }

    @Test func disablingWhileHoldingOffRestoresAndEnablingDimsAgain() {
        let rig = Rig()
        let controller = rig.started()
        rig.display.change(to: 0)
        rig.settle()

        controller.setEnabled(false)
        #expect(rig.keyboard.commands == [0, 0.6])
        #expect(controller.status == .disabled)
        #expect(rig.store.isEnabled == false)

        rig.settle()
        controller.setEnabled(true)
        #expect(rig.keyboard.commands == [0, 0.6, 0])
        #expect(controller.status == .holdingOff)
    }

    @Test func disabledDoesNothing() {
        let rig = Rig()
        rig.store.isEnabled = false
        let controller = rig.started()

        rig.display.change(to: 0)

        #expect(rig.keyboard.commands.isEmpty)
        #expect(controller.status == .disabled)
    }

    @Test func quittingWhileHoldingOffRestoresAndStopsWatching() {
        let rig = Rig()
        let controller = rig.started()
        rig.display.change(to: 0)

        controller.shutdown()

        #expect(rig.keyboard.commands == [0, 0.6])
        #expect(rig.store.savedKeyboardLevel == nil)
        #expect(rig.display.isStopped)
        #expect(rig.keyboard.isStopped)
    }

    @Test func launchAfterACrashRestoresTheLevelLeftBehind() {
        let rig = Rig()
        rig.keyboard.brightness = 0
        rig.store.savedKeyboardLevel = 0.7

        let controller = rig.started()

        #expect(rig.keyboard.commands == [0.7])
        #expect(rig.store.savedKeyboardLevel == nil)
        #expect(controller.status == .linked)
    }

    @Test func launchAfterACrashWithScreenStillOffKeepsHoldingUntilScreenOn() {
        let rig = Rig()
        rig.display.brightness = 0
        rig.keyboard.brightness = 0
        rig.store.savedKeyboardLevel = 0.7

        let controller = rig.started()
        #expect(rig.keyboard.commands.isEmpty)
        #expect(controller.status == .holdingOff)

        rig.display.change(to: 0.5)
        #expect(rig.keyboard.commands == [0.7])
    }

    @Test func launchWithScreenAlreadyOffDimsStraightAway() {
        let rig = Rig()
        rig.display.brightness = 0

        let controller = rig.started()

        #expect(rig.keyboard.commands == [0])
        #expect(controller.status == .holdingOff)
    }

    @Test func reconcileAfterWakePicksUpAChangeItNeverHeardAbout() {
        let rig = Rig()
        let controller = rig.started()
        rig.display.change(to: 0)
        rig.settle()

        rig.display.brightness = 0.8  // changed while asleep, no notification
        controller.reconcile()

        #expect(rig.display.refreshCount == 1)
        #expect(rig.keyboard.commands == [0, 0.6])
        #expect(controller.status == .linked)
    }

    @Test func reconcileWithLidClosedKeepsTheCurrentState() {
        let rig = Rig()
        let controller = rig.started()
        rig.display.change(to: 0)

        rig.display.brightness = nil
        controller.reconcile()

        #expect(controller.status == .holdingOff)
        #expect(rig.keyboard.commands == [0])
    }

    @Test func aKeyboardThatWontTurnOffDoesNotCauseAnEndlessTimerLoop() {
        let rig = Rig()
        rig.started()
        rig.keyboard.obeysCommands = false

        rig.display.change(to: 0)
        for _ in 0..<20 { rig.settle() }

        #expect(rig.keyboard.commands.count == LinkController.maxSettleChecks + 1)
        #expect(rig.time.pendingCount == 0)
    }

    @Test func aMacWithoutABacklitKeyboardIsReportedAndNeverTouched() {
        let rig = Rig()
        rig.keyboard.support = .missingHardware
        let controller = rig.started()

        rig.display.change(to: 0)
        controller.setEnabled(false)
        controller.shutdown()

        #expect(controller.status == .unsupported(.noBacklitKeyboard))
        #expect(controller.isSupported == false)
        #expect(rig.keyboard.commands.isEmpty)
    }

    @Test(arguments: [true, false])
    func aMissingSystemAPIIsReported(displayIsTheOneMissing: Bool) {
        let rig = Rig()
        if displayIsTheOneMissing {
            rig.display.support = .missingAPI
        } else {
            rig.keyboard.support = .missingAPI
        }
        let controller = rig.started()

        rig.display.change(to: 0)

        #expect(controller.status == .unsupported(.systemAPIUnavailable))
        #expect(rig.keyboard.commands.isEmpty)
    }
}
