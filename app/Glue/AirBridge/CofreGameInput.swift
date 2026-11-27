import CofreUI
import CofreKit
import GameController
import UIKit

/// Cofre's small input facade. Air remains responsible for translating the
/// injected events into the active GLFW or SDL3 Minecraft version.
public final class CofreGameInput: NSObject, GameInputService {
    public static let shared = CofreGameInput()

    private let defaults = UserDefaults.standard
    private var observers: [NSObjectProtocol] = []
    private var modeContinuations: [UUID: AsyncStream<CofreInputMode>.Continuation] = [:]
    private var detectedMode: CofreInputMode = .touch
    /// Auto: the last input used wins (plan/touch-controls.md U10).
    private var tracker = CofreInputModeTracker()
    private var lastAnnounced: CofreInputMode?
    /// Air's bridge is injected when the backend is created; it owns callback routing.
    public weak var bridge: (any CofreAirBridging)?

    public var inputMode: CofreInputMode { effectiveMode }
    public var inputModeOverride: CofreInputMode {
        get { CofreInputMode(rawValue: defaults.string(forKey: PreferenceKey.inputMode.rawValue) ?? CofreInputMode.auto.rawValue) ?? .auto }
        set {
            defaults.set(newValue.rawValue, forKey: PreferenceKey.inputMode.rawValue)
            recomputeMode()
        }
    }

    private var effectiveMode: CofreInputMode {
        inputModeOverride == .auto ? detectedMode : inputModeOverride
    }

    private override init() {
        super.init()
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .GCControllerDidConnect, .GCControllerDidDisconnect,
            .GCMouseDidConnect, .GCMouseDidDisconnect,
            .GCKeyboardDidConnect, .GCKeyboardDidDisconnect,
        ]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.recomputeMode() }
        }
        // Air installs fresh pad handlers when a controller (re)connects; chain onto those once they're in.
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) {
            [weak self] note in
            guard let pad = note.object as? GCController else { return }
            DispatchQueue.main.async {
                self?.watchedPads.remove(pad)
                self?.watch(pad)
            }
        })
        // "Became current" fires when a pad or mouse is actually used; the handlers below catch every press.
        observers.append(center.addObserver(forName: .GCControllerDidBecomeCurrent, object: nil, queue: .main) {
            [weak self] note in
            if let pad = note.object as? GCController { self?.watch(pad) }
            self?.used(.controller)
        })
        observers.append(center.addObserver(forName: .GCMouseDidBecomeCurrent, object: nil, queue: .main) {
            [weak self] _ in self?.used(.keyboardMouse)
        })
        recomputeMode()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func recomputeMode() {
        tracker.hasController = !GCController.controllers().isEmpty
        tracker.hasKeyboardOrMouse = GCKeyboard.coalesced != nil || !GCMouse.mice().isEmpty
        GCController.controllers().forEach(watch)
        watchKeyboard()
        announce()
    }

    private func used(_ mode: CofreInputMode) {
        guard tracker.lastUsed != mode else { return }
        tracker.used(mode)
        announce()
    }

    private func announce() {
        detectedMode = tracker.mode
        let mode = effectiveMode
        guard mode != lastAnnounced else { return }
        lastAnnounced = mode
        NSLog("[Cofre] input mode=%@", mode.rawValue)
        modeContinuations.values.forEach { $0.yield(mode) }
    }

    /// Chains onto the pad's handler (Air's stays first) so any press counts as controller use.
    private var watchedPads = NSHashTable<GCController>.weakObjects()
    private func watch(_ pad: GCController) {
        guard !watchedPads.contains(pad), let gamepad = pad.extendedGamepad else { return }
        watchedPads.add(pad)
        let previous = gamepad.valueChangedHandler
        gamepad.valueChangedHandler = { [weak self] g, e in
            previous?(g, e)
            DispatchQueue.main.async { self?.used(.controller) }
        }
    }

    /// The keyboard input whose handler is chained; a reconnected keyboard is a new object and gets chained again.
    private weak var watchedKeyboard: GCKeyboardInput?
    private func watchKeyboard() {
        guard let input = GCKeyboard.coalesced?.keyboardInput, input !== watchedKeyboard else { return }
        watchedKeyboard = input
        let previous = input.keyChangedHandler
        input.keyChangedHandler = { [weak self] k, b, code, pressed in
            previous?(k, b, code, pressed)
            DispatchQueue.main.async { self?.used(.keyboardMouse) }
        }
    }

    public func inputModeUpdates() -> AsyncStream<CofreInputMode> {
        AsyncStream { continuation in
            let id = UUID()
            modeContinuations[id] = continuation
            continuation.yield(effectiveMode)
            continuation.onTermination = { [weak self] _ in
                DispatchQueue.main.async { self?.modeContinuations.removeValue(forKey: id) }
            }
        }
    }

    public func noteTouchInput() { used(.touch) }

    /// Polls Air ten times a second while someone listens; yields on change.
    public func screenUpdates() -> AsyncStream<GameScreenState> {
        AsyncStream { continuation in
            let task = Task { @MainActor [weak self] in
                var last: GameScreenState?
                while !Task.isCancelled {
                    let now = self?.screenState() ?? .world
                    if now != last {
                        last = now
                        continuation.yield(now)
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func screenState() -> GameScreenState {
        guard let d = bridge?.gameScreenState() else { return .world }
        let gui = d["guiScale"]?.intValue ?? 0, ppp = d["pixelsPerPoint"]?.doubleValue ?? 0
        return GameScreenState(
            inWorld: d["inWorld"]?.boolValue ?? true, guiScale: gui > 0 ? gui : nil,
            pixelsPerPoint: ppp > 0 ? ppp : nil)
    }

    public func scroll(steps: Int) { bridge?.gameInputScroll(steps) }

    /// Set at each launch from `TouchMod.install`.
    public var hasWorldTapMod = false

    // MARK: Cofre Touch state (plan/touch-bedrock.md, "State channel")

    private var stateSource: DispatchSourceRead?
    private var stateContinuations: [UUID: AsyncStream<TouchState?>.Continuation] = [:]
    private var touchState: TouchState?
    private var touchStateAt = Date.distantPast
    private var stateConnected = false

    /// The mod's reports, nil when there are none. Starts the loopback listener on first use; a stream checks once a
    /// second whether the mod went quiet (vanilla, game closed) so the buttons fall back to generic icons.
    public func touchStateUpdates() -> AsyncStream<TouchState?> {
        listenForTouchState()
        return AsyncStream { continuation in
            let id = UUID()
            stateContinuations[id] = continuation
            continuation.yield(currentTouchState)
            let stale = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    self?.dropStaleTouchState()
                }
            }
            continuation.onTermination = { [weak self] _ in
                stale.cancel()
                DispatchQueue.main.async { self?.stateContinuations.removeValue(forKey: id) }
            }
        }
    }

    private var currentTouchState: TouchState? {
        Date().timeIntervalSince(touchStateAt) < TouchState.staleAfter ? touchState : nil
    }

    private func dropStaleTouchState() {
        guard touchState != nil, currentTouchState == nil else { return }
        touchState = nil
        stateContinuations.values.forEach { $0.yield(nil) }
    }

    /// A plain UDP socket on 127.0.0.1 read on the main queue: the JVM runs in this process, the mod sends at most
    /// once a tick, and loopback needs no network permission.
    private func listenForTouchState() {
        guard stateSource == nil else { return }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return Self.gameLog("[Cofre] touch state unavailable errno=\(errno)") }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = TouchState.port.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            Self.gameLog("[Cofre] touch state unavailable errno=\(errno)")
            close(fd)
            return
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 512)
            while true {
                let n = recv(fd, &buffer, buffer.count, 0)
                guard n > 0 else { break }
                self?.received(String(decoding: buffer[..<n], as: UTF8.self))
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        stateSource = source
        Self.gameLog("[Cofre] touch state listening port=\(TouchState.port)")
    }

    /// Into latestlog.txt while the game runs: Air sends stdout there (its NSLog is printf), but not Swift's NSLog.
    static func gameLog(_ line: String) {
        print(line)
        fflush(stdout)
    }

    private func received(_ datagram: String) {
        guard let state = TouchState(datagram: datagram) else { return }
        if !stateConnected {
            stateConnected = true
            Self.gameLog("[Cofre] touch state connected first=\(datagram)")
        }
        touchStateAt = Date()
        guard state != touchState else { return }
        touchState = state
        stateContinuations.values.forEach { $0.yield(state) }
    }

    public func press(_ key: CofreInputKey) { keyCall(key, down: true) }
    public func release(_ key: CofreInputKey) { keyCall(key, down: false) }

    private func keyCall(_ key: CofreInputKey, down: Bool) {
        bridge?.gameInputKey(key.rawValue, down: down)
    }

    public func mouseButton(_ button: CofreMouseButton, down: Bool) {
        bridge?.gameInputMouseButton(Int(button.rawValue), down: down)
    }

    public func look(deltaX: Float, deltaY: Float) { bridge?.gameInputLookX(deltaX, y: deltaY) }

    public func showKeyboard() {
        bridge?.setGameKeyboardShown(true)
    }

    public func hideKeyboard() {
        bridge?.setGameKeyboardShown(false)
    }
}

extension CofreBackendAdapter {
    public var inputMode: CofreInputMode { CofreGameInput.shared.inputMode }
    public var inputModeOverride: CofreInputMode {
        get { CofreGameInput.shared.inputModeOverride }
        set { CofreGameInput.shared.inputModeOverride = newValue }
    }
    public func press(_ key: CofreInputKey) { CofreGameInput.shared.press(key) }
    public func release(_ key: CofreInputKey) { CofreGameInput.shared.release(key) }
    public func mouseButton(_ button: CofreMouseButton, down: Bool) { CofreGameInput.shared.mouseButton(button, down: down) }
    public func look(deltaX: Float, deltaY: Float) { CofreGameInput.shared.look(deltaX: deltaX, deltaY: deltaY) }
    public func showKeyboard() { CofreGameInput.shared.showKeyboard() }
    public func hideKeyboard() { CofreGameInput.shared.hideKeyboard() }
    public func inputModeUpdates() -> AsyncStream<CofreInputMode> { CofreGameInput.shared.inputModeUpdates() }
    public func screenUpdates() -> AsyncStream<GameScreenState> { CofreGameInput.shared.screenUpdates() }
    public func noteTouchInput() { CofreGameInput.shared.noteTouchInput() }
    public func scroll(steps: Int) { CofreGameInput.shared.scroll(steps: steps) }
}
