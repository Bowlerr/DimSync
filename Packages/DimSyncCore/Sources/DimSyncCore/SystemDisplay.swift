import CoreGraphics
import Foundation

/// Built-in display brightness via the private DisplayServices framework, loaded at runtime
/// so a missing symbol means "unsupported" rather than a launch failure.
@MainActor
public final class SystemDisplay: DisplayBrightnessSource {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Register = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?, CFNotificationCallback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?) -> Int32

    private let getBrightness: GetBrightness?
    private let register: Register?
    private let unregister: Unregister?

    private var registeredDisplay: CGDirectDisplayID?
    private var onChange: (@MainActor (Float) -> Void)?

    public init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            guard let handle, let pointer = dlsym(handle, name) else { return nil }
            return unsafeBitCast(pointer, to: type)
        }
        getBrightness = symbol("DisplayServicesGetBrightness", as: GetBrightness.self)
        register = symbol("DisplayServicesRegisterForBrightnessChangeNotifications", as: Register.self)
        unregister = symbol("DisplayServicesUnregisterForBrightnessChangeNotifications", as: Unregister.self)
    }

    public var support: HardwareSupport {
        getBrightness != nil && register != nil && unregister != nil ? .supported : .missingAPI
    }

    public var brightness: Float? {
        guard let getBrightness, let display = Self.builtInDisplay() else { return nil }
        var level: Float = 0
        guard getBrightness(display, &level) == 0 else { return nil }
        return level
    }

    public func start(onChange: @escaping @MainActor (Float) -> Void) {
        self.onChange = onChange
        refresh()
    }

    public func refresh() {
        guard onChange != nil, let register else { return }
        unregisterCurrent()
        guard let display = Self.builtInDisplay() else { return }
        if register(display, observerToken, Self.callback) == 0 {
            registeredDisplay = display
        }
    }

    public func stop() {
        unregisterCurrent()
        onChange = nil
    }

    private func unregisterCurrent() {
        guard let unregister, let display = registeredDisplay else { return }
        _ = unregister(display, observerToken)
        registeredDisplay = nil
    }

    private var observerToken: UnsafeRawPointer {
        UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque())
    }

    private func handleChange() {
        guard let level = brightness else { return }
        onChange?(level)
    }

    /// The observer is this object, unretained: it lives for the whole run and unregisters in
    /// `stop()` before it could go away.
    private static let callback: CFNotificationCallback = { _, observer, _, _, _ in
        guard let observer else { return }
        let source = Unmanaged<SystemDisplay>.fromOpaque(observer).takeUnretainedValue()
        if Thread.isMainThread {
            MainActor.assumeIsolated { source.handleChange() }
        } else {
            Task { @MainActor in source.handleChange() }
        }
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
