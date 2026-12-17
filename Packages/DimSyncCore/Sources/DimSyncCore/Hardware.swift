import Foundation

public enum HardwareSupport: Equatable, Sendable {
    case supported
    /// This Mac doesn't have the hardware at all.
    case missingHardware
    /// The private system API isn't there on this macOS.
    case missingAPI
}

/// The built-in display's brightness, 0...1, with change callbacks.
@MainActor
public protocol DisplayBrightnessSource: AnyObject {
    var support: HardwareSupport { get }
    /// Current brightness, or nil when there is no built-in display online (lid closed).
    var brightness: Float? { get }
    func start(onChange: @escaping @MainActor (Float) -> Void)
    /// Re-resolve the built-in display and re-register. Call after wake or reconfiguration.
    func refresh()
    func stop()
}

/// The built-in keyboard's backlight.
@MainActor
public protocol KeyboardBacklight: AnyObject {
    var support: HardwareSupport { get }
    /// The level the backlight is currently lit at, 0...1. Reads 0 when macOS suppresses it
    /// in a bright room.
    var brightness: Float { get }
    /// Fades to `level` using the system's own fade.
    func setBrightness(_ level: Float)
    func start(onChange: @escaping @MainActor () -> Void)
    func stop()
}

/// Settings that must survive a relaunch.
@MainActor
public protocol LinkStore: AnyObject {
    var isEnabled: Bool { get set }
    /// The keyboard level to put back. Non-nil only while DimSync is holding the keyboard off,
    /// so a value found at launch means the last run ended without restoring it.
    var savedKeyboardLevel: Float? { get set }
}

@MainActor
public final class UserDefaultsLinkStore: LinkStore {
    private let defaults: UserDefaults
    private static let enabledKey = "isEnabled"
    private static let savedKey = "savedKeyboardLevel"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.enabledKey: true])
    }

    public var isEnabled: Bool {
        get { defaults.bool(forKey: Self.enabledKey) }
        set { defaults.set(newValue, forKey: Self.enabledKey) }
    }

    public var savedKeyboardLevel: Float? {
        get { defaults.object(forKey: Self.savedKey) as? Float }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.savedKey)
            } else {
                defaults.removeObject(forKey: Self.savedKey)
            }
        }
    }
}
