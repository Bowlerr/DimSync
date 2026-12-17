import Foundation
import ObjectiveC

/// Built-in keyboard backlight via `KeyboardBrightnessClient` in the private CoreBrightness
/// framework, loaded and checked at runtime so a missing class or method means "unsupported".
@MainActor
public final class SystemKeyboard: KeyboardBacklight {
    private typealias GetFloat = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias GetBool = @convention(c) (AnyObject, Selector, UInt64) -> Bool
    private typealias SetFloat = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias RegisterBlock = @convention(c) (AnyObject, Selector, NSArray, UInt64, AnyObject) -> Void
    /// (property key, new value, keyboard ID). Only used as a "something changed" signal.
    private typealias ChangeBlock = @convention(block) (AnyObject?, AnyObject?, UInt64) -> Void

    private static let getBrightness = NSSelectorFromString("brightnessForKeyboard:")
    /// Fades with the system's own timing: 500 ms to zero, 350 ms to anything else.
    private static let setBrightness = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let copyIDs = NSSelectorFromString("copyKeyboardBacklightIDs")
    private static let isBuiltIn = NSSelectorFromString("isKeyboardBuiltIn:")
    private static let registerNotification = NSSelectorFromString("registerNotificationForKeys:keyboardID:block:")
    private static let unregisterNotification = NSSelectorFromString("unregisterKeyboardNotificationBlock")
    private static let watchedKeys = ["KeyboardBacklightBrightness", "KeyboardBacklightSuppressed"]

    private let client: NSObject?
    private let keyboardID: UInt64
    public let support: HardwareSupport
    private var isObserving = false

    public init() {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        guard
            let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type,
            [Self.getBrightness, Self.setBrightness, Self.copyIDs, Self.isBuiltIn,
             Self.registerNotification, Self.unregisterNotification]
                .allSatisfy({ type.instancesRespond(to: $0) })
        else {
            client = nil
            keyboardID = 0
            support = .missingAPI
            return
        }
        let candidate = type.init()
        let ids = (candidate.perform(Self.copyIDs)?.takeRetainedValue() as? [NSNumber]) ?? []
        let builtIn = ids.map(\.uint64Value).first { id in
            unsafeBitCast(candidate.method(for: Self.isBuiltIn), to: GetBool.self)(candidate, Self.isBuiltIn, id)
        }
        client = builtIn == nil ? nil : candidate
        keyboardID = builtIn ?? 0
        support = builtIn == nil ? .missingHardware : .supported
    }

    public var brightness: Float {
        guard let client else { return 0 }
        return unsafeBitCast(client.method(for: Self.getBrightness), to: GetFloat.self)(
            client, Self.getBrightness, keyboardID)
    }

    public func setBrightness(_ level: Float) {
        guard let client else { return }
        _ = unsafeBitCast(client.method(for: Self.setBrightness), to: SetFloat.self)(
            client, Self.setBrightness, min(max(level, 0), 1), keyboardID)
    }

    public func start(onChange: @escaping @MainActor () -> Void) {
        guard let client, !isObserving else { return }
        isObserving = true
        // Delivered on a queue of the framework's choosing, so hop to the main actor.
        let block: ChangeBlock = { _, _, _ in
            Task { @MainActor in onChange() }
        }
        unsafeBitCast(client.method(for: Self.registerNotification), to: RegisterBlock.self)(
            client, Self.registerNotification, Self.watchedKeys as NSArray, keyboardID, block as AnyObject)
    }

    public func stop() {
        guard let client, isObserving else { return }
        isObserving = false
        client.perform(Self.unregisterNotification)
    }
}
