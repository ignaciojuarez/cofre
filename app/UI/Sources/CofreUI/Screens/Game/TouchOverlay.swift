import CofreKit
import SwiftUI

// The in-game touch overlay (plan/touch-controls.md, plan/touch-bedrock.md). In the world it owns every touch except
// the game's hotbar: stick, buttons, and the rest of the screen for look (drag), tap and hold. With Cofre Touch the
// overlay only sends raw gestures and the game applies Bedrock's rules; without it a tap is a right click and a hold
// a left one. On a game screen it only shows keyboard and close, and the game handles the touches. Hardware input
// modes hide it.

@MainActor @Observable
public final class TouchOverlayModel {
    public var settings: TouchControlSettings
    public var traySettings: QuickTraySettings
    public var screen = GameScreenState.world
    public var mode = CofreInputMode.touch
    /// Glyph context; stays `.walking` until a player-state source exists.
    public var context = PlayerContext.walking
    /// Cofre Touch's report (held item, target, icons); nil without the mod.
    public var touchState: TouchState?
    /// Safe area of the game window (the host updates it).
    public var insets = EdgeInsetsValue()
    public internal(set) var idle = false
    var pressed: Set<TouchControl> = []
    var sneak = SneakToggle()
    var sneakPressedAt: TimeInterval = 0
    var trayOpen = false
    var hudHidden = false
    var tabHeld = false
    /// The iOS keyboard is on screen, whoever opened it (⌨, the game, or SDL). ⌨ toggles it.
    var keyboardUp = false
    /// Where the stick is centered while a thumb is on it.
    var stickCenter: CGPoint?
    var knob = CGSize.zero
    var stickKeys: Set<CofreInputKey> = []
    var world: WorldTouch?
    /// Where the current look-zone finger started; a new start point means a new finger.
    @ObservationIgnored var lookStart: CGPoint?
    /// Independent button gestures let camera look and movement continue while Attack or Use is held.
    var actionTouches: [TouchControl: WorldTouch] = [:]
    /// This finger started on the hotbar: it picked a slot and does nothing else until it lifts.
    @ObservationIgnored var touchOnHotbar = false
    var hapticTick = 0
    /// Minimal: this jump press already turned into a sneak swipe.
    var swiped = false
    var pixelsPerPoint: CGFloat = 3
    /// "Edit layout": controls move instead of sending input; `draft` is saved on Done.
    public internal(set) var editing = false
    var selected: TouchControl?
    var draft = TouchCustomLayout()
    /// The overlay's size, for the size class and placement math (the view keeps it current).
    @ObservationIgnored var lastSize = CGSize(width: 874, height: 402)
    /// ⋮ › Edit: the small "what to edit" chooser is up.
    var choosingEdit = false
    /// The settings sheet over the paused game (quick menu or controls).
    var editSheet: EditTarget?
    /// The editor or a sheet opened the pause menu, so closing it closes the menu again.
    @ObservationIgnored private var pausedForEditing = false

    let input: (any GameInputService)?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var holdTask: Task<Void, Never>?
    @ObservationIgnored private var actionHoldTasks: [TouchControl: Task<Void, Never>] = [:]
    @ObservationIgnored private var settingsObserver: NSObjectProtocol?
    @ObservationIgnored private var keyboardObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var trayTapTasks: [QuickTrayActionID: Task<Void, Never>] = [:]
    var latchedTrayActions: [QuickTrayActionID: QuickTrayAction] = [:]

    public init(input: (any GameInputService)?, settings: TouchControlSettings = .load()) {
        self.input = input
        self.settings = settings
        self.traySettings = .load()
    }

    public func start() {
        guard let input, tasks.isEmpty else { return }
        tasks.append(Task { [weak self] in
            for await mode in input.inputModeUpdates() { self?.setMode(mode) }
        })
        tasks.append(Task { [weak self] in
            for await screen in input.screenUpdates() { self?.setScreen(screen) }
        })
        tasks.append(Task { [weak self] in
            for await state in input.touchStateUpdates() { self?.touchState = state }
        })
        settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let fresh = TouchControlSettings.load()
                if fresh != self.settings { self.settings = fresh }
                self.openRequestedEditor()
                let tray = QuickTraySettings.load()
                if tray != self.traySettings { self.traySettings = tray }
            }
        }
        #if canImport(UIKit)
            keyboardObservers = [
                (UIResponder.keyboardWillShowNotification, true), (UIResponder.keyboardWillHideNotification, false),
            ].map { name, up in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.keyboardUp = up }
                }
            }
        #endif
        scheduleIdle()
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
        idleTask?.cancel()
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        keyboardObservers.forEach(NotificationCenter.default.removeObserver)
        keyboardObservers = []
        releaseAll()
    }

    func setMode(_ mode: CofreInputMode) {
        if mode != .touch { releaseAll() }
        self.mode = mode
    }

    func setScreen(_ screen: GameScreenState) {
        if !screen.inWorld { releaseAll() }
        self.screen = screen
        openRequestedEditor()
    }

    // MARK: Edit layout

    /// Settings › Controls asked for the editor: open it once the player is in a world.
    func openRequestedEditor() {
        guard settings.editLayoutRequested, screen.inWorld, mode == .touch || mode == .auto else { return }
        settings.editLayoutRequested = false
        settings.save()
        beginEditing()
    }

    /// Everything the style shows in the world, the action buttons included.
    var editableControls: [TouchControl] {
        TouchLayout.controls(
            style: settings.style, screen: .world, mode: .touch, actionButtons: settings.actionButtons)
    }

    private var sizeKey: String { TouchSizeClass.of(lastSize).rawValue }

    /// ⋮ › Edit: ask what to edit.
    func chooseEdit() {
        editTray()
        choosingEdit = true
    }

    /// The chooser's pick: buttons open the layout editor; the rest open a sheet over the paused game.
    func edit(_ target: EditTarget) {
        choosingEdit = false
        guard target != .buttons else { return beginEditing() }
        releaseAll()
        pauseGame()
        editSheet = target
    }

    /// Releases everything and pauses the game (Esc opens the pause menu) while the player arranges controls.
    public func beginEditing() {
        guard !editing else { return }
        releaseAll()
        draft = settings.layouts[sizeKey] ?? TouchCustomLayout()
        selected = nil
        pauseGame()
        editing = true
    }

    private func pauseGame() {
        guard screen.inWorld, !pausedForEditing else { return }
        tap(.escape)
        pausedForEditing = true
    }

    /// Back to the world once neither the editor nor a sheet is open (a sheet over the editor keeps it paused).
    func resumeGame() {
        guard !editing, editSheet == nil else { return }
        if pausedForEditing, !screen.inWorld { tap(.escape) }
        pausedForEditing = false
    }

    public func finishEditing(save: Bool) {
        guard editing else { return }
        if save {
            settings.layouts[sizeKey] = draft.placements.isEmpty ? nil : draft
            settings.save()
        }
        editing = false
        selected = nil
        resumeGame()
    }

    /// Back to the style's positions (saved on Done).
    func resetLayout() {
        draft = TouchCustomLayout()
    }

    /// The style's own frames, before the player's placements.
    func styleFrames(in size: CGSize) -> [TouchControl: CGRect] {
        TouchLayout.frames(
            style: settings.style, size: size, insets: insets,
            scale: TouchLayout.scale(for: size, buttonScale: settings.buttonScale), leftHanded: settings.leftHanded,
            hotbar: hotbar(in: size), actionButtons: settings.actionButtons)
    }

    /// Drag: the control's center follows the finger, snapped to the grid and kept on screen.
    func moveControl(_ c: TouchControl, center: CGPoint, in size: CGSize) {
        guard c.movable, let base = styleFrames(in: size)[c] else { return }
        let old = draft[c]
        let scale = old?.scale ?? 1
        draft[c] = TouchLayout.placement(
            center: center, side: base.width * scale, scale: scale, opacity: old?.opacity, size: size, insets: insets)
    }

    /// Slider or pinch. A control not moved yet keeps its current center.
    func setScale(_ c: TouchControl, _ scale: Double, in size: CGSize) {
        guard c.movable, let base = styleFrames(in: size)[c], let now = frames(in: size)[c] else { return }
        let clamped = min(max(scale, ControlPlacement.scales.lowerBound), ControlPlacement.scales.upperBound)
        draft[c] = TouchLayout.placement(
            center: CGPoint(x: now.midX, y: now.midY), side: base.width * clamped, scale: clamped,
            opacity: draft[c]?.opacity, size: size, insets: insets)
    }

    func setOpacity(_ c: TouchControl, _ opacity: Double?, in size: CGSize) {
        guard c.movable else { return }
        if draft[c] == nil { setScale(c, 1, in: size) }
        draft[c]?.opacity = opacity.map {
            min(max($0, ControlPlacement.opacities.lowerBound), ControlPlacement.opacities.upperBound)
        }
    }

    /// Per-control opacity, relative to the overlay's.
    func controlOpacity(_ c: TouchControl) -> Double {
        (editing ? draft[c] : settings.layout(for: lastSize)?[c])?.opacity ?? 1
    }

    // MARK: Derived

    public var controls: [TouchControl] {
        TouchLayout.controls(
            style: settings.style, screen: screen, mode: mode, hudHidden: hudHidden,
            actionButtons: settings.actionButtons, keyboard: screenKeyboard)
    }

    /// ⌨ on a game screen: with Cofre Touch only while a text field or chat has focus, to put the keyboard away, or
    /// beside a JEI/EMI/REI search whose focus the game can't report. Without the mod (vanilla) Cofre can't tell, so
    /// it stays.
    var screenKeyboard: Bool { keyboardUp || touchState.map { $0.typing || $0.sideSearch } ?? true }

    /// The open container's panel in points, from Cofre Touch.
    func panel() -> CGRect? {
        guard let state = touchState, state.screenOpen else { return nil }
        return TouchLayout.panelPoints(
            state.panel, guiScale: state.guiScale ?? screen.guiScale,
            pixelsPerPoint: CGFloat(screen.pixelsPerPoint ?? Double(pixelsPerPoint)))
    }

    var holding: Bool { !pressed.isEmpty || stickCenter != nil || world != nil }

    /// Cofre Touch runs in this game: gestures go out as raw keys and the game decides.
    var gestureMod: Bool { input?.hasWorldTapMod == true }

    /// Bedrock's interact chip above the hotbar: the action for the entity under the crosshair (Trade, Ride…).
    public var hint: String? {
        guard gestureMod, !editing, screen.inWorld, !hudHidden, !controls.isEmpty, touchState?.screenOpen != true else {
            return nil
        }
        return touchState?.hint
    }

    /// The chip does what Use does on that entity.
    func interact() {
        touched()
        buzz()
        tap(.useButton)
    }

    public var opacity: Double {
        if hudHidden { return 0.3 }
        return settings.opacity(idleFor: idle ? .infinity : 0, holding: holding)
    }

    func frames(in size: CGSize) -> [TouchControl: CGRect] {
        let k = TouchLayout.scale(for: size, buttonScale: settings.buttonScale)
        var f = TouchLayout.customized(
            styleFrames(in: size), layout: editing ? draft : settings.layout(for: size), size: size, insets: insets)
        f.merge(TouchLayout.screenButtons(panel: panel(), size: size, insets: insets, scale: k)) { $1 }
        return f
    }

    func hotbar(in size: CGSize) -> CGRect {
        TouchLayout.hotbar(in: size, screen: screen, defaultPixelsPerPoint: pixelsPerPoint)
    }

    /// Hit test for the UIKit host: which touches the overlay keeps (the rest go to the game's menus).
    public func captures(_ p: CGPoint, in size: CGSize) -> Bool {
        if editing || choosingEdit { return true }
        let shown = controls
        guard !shown.isEmpty else { return false }
        // In the world every touch is ours, the hotbar included; on game screens only our buttons are.
        if trayOpen || screen.inWorld { return true }
        return shown.compactMap { frames(in: size)[$0] }.contains { TouchLayout.hitRect($0).contains(p) }
    }

    // MARK: Idle (rule U4)

    func touched() {
        if idle { idle = false }
        input?.noteTouchInput()
        scheduleIdle()
    }

    private func scheduleIdle() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TouchControlSettings.idleDelay))
            guard !Task.isCancelled, let self, !self.holding else { return }
            self.idle = true
        }
    }

    // MARK: Keys

    private var down: Set<CofreInputKey> = []

    func press(_ key: CofreInputKey) {
        guard down.insert(key).inserted else { return }
        input?.press(key)
    }

    func release(_ key: CofreInputKey) {
        guard down.remove(key) != nil else { return }
        input?.release(key)
    }

    func tap(_ key: CofreInputKey) {
        press(key)
        release(key)
    }

    func pressChord(_ keys: [CofreInputKey]) { keys.forEach(press) }
    func releaseChord(_ keys: [CofreInputKey]) { keys.reversed().forEach(release) }

    func trayActionDown(_ action: QuickTrayAction) {
        touched()
        if action.id == .keyboard { toggleKeyboard(); return }
        switch action.mode {
        case .tap:
            pressChord(action.keys)
            trayTapTasks[action.id]?.cancel()
            trayTapTasks[action.id] = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, let self else { return }
                self.releaseChord(action.keys)
                self.trayTapTasks[action.id] = nil
            }
        case .hold:
            guard latchedTrayActions[action.id] == nil else { return }
            pressChord(action.keys)
            latchedTrayActions[action.id] = action
        case .toggle:
            if let old = latchedTrayActions.removeValue(forKey: action.id) { releaseChord(old.keys) }
            else { pressChord(action.keys); latchedTrayActions[action.id] = action }
        }
    }

    func trayActionUp(_ action: QuickTrayAction) {
        guard action.mode == .hold, let old = latchedTrayActions.removeValue(forKey: action.id) else { return }
        releaseChord(old.keys)
    }

    func releaseLatchedTrayActions() {
        trayTapTasks.values.forEach { $0.cancel() }
        trayTapTasks.removeAll()
        latchedTrayActions.values.forEach { releaseChord($0.keys) }
        latchedTrayActions.removeAll()
    }

    private func buzz() { if settings.haptics { hapticTick += 1 } }

    func releaseAll() {
        releaseLatchedTrayActions()
        down.forEach { input?.release($0) }
        down = []
        // With Cofre Touch the gesture keys were in `down`; without it the mouse buttons need lifting.
        if world?.attacking == true, !gestureMod { input?.mouseButton(.left, down: false) }
        for (control, touch) in actionTouches where touch.attacking && !gestureMod {
            input?.mouseButton(control == .attack ? .left : .right, down: false)
        }
        actionHoldTasks.values.forEach { $0.cancel() }
        actionHoldTasks.removeAll()
        actionTouches.removeAll()
        world = nil
        stickCenter = nil
        knob = .zero
        stickKeys = []
        pressed = []
        sneak = SneakToggle()
        tabHeld = false
        trayOpen = false
        holdTask?.cancel()
    }

    // MARK: Buttons

    func buttonDown(_ c: TouchControl) {
        if (c == .attack || c == .use) && !settings.actionButtons { return }
        guard pressed.insert(c).inserted else { return }
        touched()
        if c != .attack && c != .use { buzz() }
        let now = ProcessInfo.processInfo.systemUptime
        switch c {
        case .jump: press(.jump)
        case .sneak:
            sneakPressedAt = now
            if sneak.press(time: now) { press(.sneak) }
        case .attack, .use:
            // With Cofre Touch the key stays down as long as the finger; the game tells a tap from a hold.
            if gestureMod { press(c == .attack ? .attackButton : .useButton) }
            let hold = min(max(settings.holdToBreak, 0.1), 0.5)
            actionTouches[c] = WorldTouch(at: .zero, time: now, holdAfter: hold)
            actionHoldTasks[c]?.cancel()
            actionHoldTasks[c] = Task { [weak self] in
                try? await Task.sleep(for: .seconds(hold))
                guard !Task.isCancelled, let self, var touch = self.actionTouches[c] else { return }
                let actions = touch.tick(time: ProcessInfo.processInfo.systemUptime)
                self.actionTouches[c] = touch
                self.perform(actions, button: c)
                self.actionHoldTasks[c] = nil
            }
        default: break
        }
    }

    func buttonUp(_ c: TouchControl) {
        guard pressed.remove(c) != nil else { return }
        scheduleIdle()
        let now = ProcessInfo.processInfo.systemUptime
        switch c {
        case .jump: release(.jump)
        case .sneak:
            if sneak.release(time: now, pressedAt: sneakPressedAt) { release(.sneak) }
        case .pause, .menu:
            // ⋮ opens the menu (Pause is its first tile). With the HUD hidden it's the only button, so it brings
            // the HUD back first.
            if hudHidden {
                tap(.f1)
                hudHidden = false
            } else {
                trayOpen.toggle()
            }
        case .chat: tap(.chat)
        case .inventory: tap(.inventory)
        case .keyboard: toggleKeyboard()
        case .close: tap(.escape)
        case .attack, .use:
            actionHoldTasks[c]?.cancel()
            actionHoldTasks[c] = nil
            if gestureMod { release(c == .attack ? .attackButton : .useButton) }
            guard var touch = actionTouches.removeValue(forKey: c) else { return }
            // If release races the hold task at the threshold, classify it from the final timestamp first.
            let hold = touch.tick(time: now)
            perform(hold + touch.end(time: now), button: c)
        case .stick: break
        }
    }

    /// Minimal layout: swipe down on jump toggles sneak.
    func jumpSwipedDown() {
        if sneak.toggle() { press(.sneak) } else { release(.sneak) }
        buzz()
    }

    func select(_ item: TrayItem) {
        touched()
        buzz()
        if item != .players { trayOpen = false }
        switch item {
        case .pause: tap(.escape)
        case .chat: tap(.chat)
        case .inventory: tap(.inventory)
        case .view: tap(.f5)
        case .players:
            tabHeld.toggle()
            tabHeld ? press(.tab) : release(.tab)
        case .drop: tap(.drop)
        case .swap: tap(.swapHands)
        case .hideHUD:
            tap(.f1)
            hudHidden.toggle()
        case .keyboard: toggleKeyboard()
        }
    }

    func editTray() {
        releaseLatchedTrayActions()
        trayOpen = false
    }

    func toggleKeyboard() {
        keyboardUp ? input?.hideKeyboard() : input?.showKeyboard()
    }

    // MARK: Stick

    func stickBegan(at p: CGPoint, rest: CGRect) {
        touched()
        trayOpen = false
        // Classic keeps its fixed stick when the thumb lands on it; anywhere else in the strip it follows the thumb.
        let onRest = settings.style == .classic && TouchLayout.hitRect(rest).contains(p)
        stickCenter = onRest ? CGPoint(x: rest.midX, y: rest.midY) : p
        stickMoved(to: p, radius: rest.width / 2)
    }

    func stickMoved(to p: CGPoint, radius: CGFloat) {
        guard let c = stickCenter else { return }
        var d = CGSize(width: p.x - c.x, height: p.y - c.y)
        let len = hypot(d.width, d.height), limit = radius * 0.59
        if len > limit { d = CGSize(width: d.width / len * limit, height: d.height / len * limit) }
        knob = d
        let keys = StickKeys.keys(dx: d.width, dy: d.height, radius: limit)
        for k in stickKeys.subtracting(keys) { release(k) }
        for k in keys.subtracting(stickKeys) { press(k) }
        stickKeys = keys
    }

    func stickEnded() {
        stickKeys.forEach(release)
        stickKeys = []
        stickCenter = nil
        knob = .zero
        scheduleIdle()
    }

    // MARK: World (look, use, attack)

    func worldBegan(at p: CGPoint, size: CGSize) {
        touched()
        if let slot = TouchLayout.hotbarSlot(at: p, in: hotbar(in: size)),
            let key = CofreInputKey(rawValue: String(slot + 1))
        {
            touchOnHotbar = true
            tap(key)
            buzz()
            return
        }
        if trayOpen {
            trayOpen = false
            return
        }
        if tabHeld {
            tabHeld = false
            release(.tab)
        }
        let hold = min(max(settings.holdToBreak, 0.1), 0.5)
        world = WorldTouch(
            at: p, time: ProcessInfo.processInfo.systemUptime, holdAfter: hold, lookOnly: settings.actionButtons)
        holdTask?.cancel()
        guard !settings.actionButtons else { return }
        holdTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled, let self, var w = self.world else { return }
            let actions = w.tick(time: ProcessInfo.processInfo.systemUptime)
            self.world = w
            self.perform(actions)
        }
    }

    func worldMoved(to p: CGPoint) {
        guard var w = world else { return }
        let actions = w.move(to: p, time: ProcessInfo.processInfo.systemUptime)
        world = w
        perform(actions)
    }

    func worldEnded() {
        touchOnHotbar = false
        holdTask?.cancel()
        guard var w = world else { return }
        let actions = w.end(time: ProcessInfo.processInfo.systemUptime)
        world = nil
        perform(actions)
        scheduleIdle()
    }

    /// `button`: the action button these came from; nil for the world. With Cofre Touch, world taps and holds become
    /// the tap and hold keys (the game picks attack, use, eat, break or interact) and the buttons already hold their
    /// key, so their actions only buzz. Without it: tap = right click, hold = left button, buttons = their mouse button.
    private func perform(_ actions: [WorldTouch.Action], button: TouchControl? = nil) {
        let mouse: CofreMouseButton? = button.map { $0 == .attack ? .left : .right }
        for a in actions {
            switch a {
            case .look(let dx, let dy):
                let d = settings.lookDelta(dx: dx, dy: dy, pixelsPerPoint: pixelsPerPoint)
                input?.look(deltaX: d.x, deltaY: d.y)
            case .use where gestureMod:
                if button == nil { tap(.worldTap) }
            case .use:
                let m = mouse ?? .right
                input?.mouseButton(m, down: true)
                input?.mouseButton(m, down: false)
            case .attackDown:
                buzz()
                if !gestureMod { input?.mouseButton(mouse ?? .left, down: true) }
                else if button == nil { press(.worldHold) }
            case .attackUp where gestureMod:
                if button == nil { release(.worldHold) }
            case .attackUp: input?.mouseButton(mouse ?? .left, down: false)
            }
        }
    }
}

// MARK: - View

public struct TouchOverlayView: View {
    @Bindable var model: TouchOverlayModel
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: TouchOverlayModel) { self.model = model }

    public var body: some View {
        GeometryReader { g in
            let size = g.size
            let f = model.frames(in: size)
            let k = TouchLayout.scale(for: size, buttonScale: model.settings.buttonScale)
            let shown = model.controls
            ZStack(alignment: .topLeading) {
                if model.editing {
                    TouchLayoutEditor(model: model, size: size, quickMenu: { model.editSheet = .quickMenu }) { glyph($0) }
                } else {
                    play(size: size, frames: f, k: k, shown: shown)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .coordinateSpace(name: "cofreOverlay")
            .opacity(model.editing ? 1 : model.opacity)
            .animation(
                reduceMotion ? nil : .easeOut(duration: model.idle ? 0.4 : TouchControlSettings.restoreDuration),
                value: model.opacity)
            .onAppear { model.lastSize = size }
            .onChange(of: size) { _, new in model.lastSize = new }
        }
        .ignoresSafeArea()
        .onAppear { model.pixelsPerPoint = displayScale }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: model.hapticTick)
        .sheet(item: $model.editSheet, onDismiss: { model.resumeGame() }) { target in
            switch target {
            case .quickMenu: QuickTrayEditorView()
            case .controls:
                #if canImport(UIKit)
                    if let store = CofreUI.store { GameControlsSheet().environment(store) }
                #endif
            case .buttons: EmptyView()
            }
        }
    }

    /// Normal play: look surface, stick, buttons, chip and tray.
    @ViewBuilder
    private func play(size: CGSize, frames f: [TouchControl: CGRect], k: CGFloat, shown: [TouchControl]) -> some View {
                if model.screen.inWorld && !shown.isEmpty { lookSurface(size: size) }
                if shown.contains(.stick), let rest = f[.stick] { stick(rest: rest, size: size) }
                ForEach(shown.filter { $0 != .stick }, id: \.self) { c in
                    if let r = f[c] { button(c, frame: r) }
                }
                if let hint = model.hint { interactChip(hint, hotbar: model.hotbar(in: size)) }
                if model.trayOpen, let anchor = f[model.settings.style == .minimal ? .menu : .pause] {
                    tray(anchor: anchor, size: size, k: k)
                }
                if model.choosingEdit { editChooser() }
                if !model.latchedTrayActions.isEmpty, let anchor = f[model.settings.style == .minimal ? .menu : .pause] {
                    Button("Release") { model.releaseLatchedTrayActions() }
                        .font(.cofre(.chip)).foregroundStyle(Color.cofre.ink)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Color.black.opacity(0.7))
                        .overlay { Rectangle().strokeBorder(Color.cofre.accent, lineWidth: 2) }
                        .position(x: anchor.midX, y: anchor.maxY + 30)
                        .accessibilityLabel("Release quick actions")
                }
    }

    private func lookSurface(size: CGSize) -> some View {
        let zone = TouchLayout.lookZone(
            size: size, leftHanded: model.settings.leftHanded, fraction: model.settings.stickArea)
        return Color.clear
            .frame(width: zone.width, height: zone.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("cofreOverlay"))
                    .onChanged { v in
                        // Begin on the first update even if the finger already moved: under load SwiftUI's first
                        // update can carry movement, and waiting for a zero translation dropped the whole touch.
                        if v.startLocation != model.lookStart {
                            model.lookStart = v.startLocation
                            if !model.touchOnHotbar { model.worldBegan(at: v.startLocation, size: size) }
                        }
                        model.worldMoved(to: v.location)
                    }
                    .onEnded { _ in
                        model.lookStart = nil
                        model.worldEnded()
                    }
            )
            .position(x: zone.midX, y: zone.midY)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func stick(rest: CGRect, size: CGSize) -> some View {
        let style = model.settings.style
        let zone = TouchLayout.stickZone(size: size, leftHanded: model.settings.leftHanded, fraction: model.settings.stickArea)
        Color.clear.frame(width: zone.width, height: zone.height).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let start = CGPoint(x: zone.minX + v.startLocation.x, y: zone.minY + v.startLocation.y)
                        // The hotbar reaches into the strip: a touch there picks a slot, as everywhere else.
                        if model.stickCenter == nil, !model.touchOnHotbar {
                            if TouchLayout.hotbarSlot(at: start, in: model.hotbar(in: size)) != nil {
                                model.worldBegan(at: start, size: size)
                                return
                            }
                            model.stickBegan(at: start, rest: rest)
                        }
                        guard !model.touchOnHotbar else { return }
                        model.stickMoved(
                            to: CGPoint(x: zone.minX + v.location.x, y: zone.minY + v.location.y), radius: rest.width / 2)
                    }
                    .onEnded { _ in model.touchOnHotbar ? model.worldEnded() : model.stickEnded() }
            )
            .accessibilityLabel(Text("Move"))
            .position(x: zone.midX, y: zone.midY)
        let center = model.stickCenter ?? CGPoint(x: rest.midX, y: rest.midY)
        if style != .minimal || model.stickCenter != nil {
            StickView(
                size: rest.width, knob: model.knob, sprinting: model.stickKeys.contains(.sprint),
                faint: model.idle && model.stickCenter == nil
            )
            .opacity(model.controlOpacity(.stick))
            .position(center)
            .allowsHitTesting(false)
        }
    }

    func glyph(_ c: TouchControl) -> OverlayGlyph {
        switch c {
        case .jump: OverlayGlyph(TouchLayout.jumpGlyph(model.context))
        case .sneak: OverlayGlyph(TouchLayout.sneakGlyph(model.context))
        case .attack: .icon(TouchIcon.attack(model.touchState))
        case .use: .icon(TouchIcon.use(model.touchState))
        case .pause: .moreVertical
        case .chat: .chat
        case .inventory: .dots
        case .menu: .menu
        case .keyboard: .keyboard
        case .close: .close
        case .stick: .jump
        }
    }

    /// What Attack or Use would do now, from Cofre Touch's icon.
    private func actionTitle(_ c: TouchControl) -> String? {
        switch c {
        case .attack where TouchIcon.isContext(model.touchState?.attackIcon): TouchIcon.attack(model.touchState).title
        case .use where TouchIcon.isContext(model.touchState?.useIcon): TouchIcon.use(model.touchState).title
        default: nil
        }
    }

    private func label(_ c: TouchControl) -> Text {
        switch c {
        case .jump: Text("Jump")
        case .sneak: model.sneak.locked ? Text("Sneak, locked") : Text("Sneak")
        case .attack: Text("Attack")
        case .use: Text("Use")
        case .pause: Text("Menu")
        case .chat: Text("Chat")
        case .inventory: Text("Inventory")
        case .menu: Text("More")
        case .keyboard: model.keyboardUp ? Text("Hide keyboard") : Text("Keyboard")
        case .close: Text("Close")
        case .stick: Text("Move")
        }
    }

    /// Bedrock's contextual button: a word above the hotbar (clear of hearts and hunger) while aiming at an entity
    /// with an extra action. Tapping it uses the entity, as a long press on it does.
    private func interactChip(_ hint: String, hotbar: CGRect) -> some View {
        Button { model.interact() } label: {
            Text(verbatim: TouchHint.label(hint)).font(.cofre(.chip)).foregroundStyle(Color.cofre.ink)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.black.opacity(0.55))
                .overlay { Rectangle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: hotbar.midX, y: hotbar.minY - hotbar.height * 2.4)
    }

    private func button(_ c: TouchControl, frame r: CGRect) -> some View {
        let hit = TouchLayout.hitRect(r)
        let on = (c == .sneak && model.sneak.locked) || (model.trayOpen && (c == .pause || c == .menu))
            || (model.tabHeld && c == .pause) || (model.keyboardUp && c == .keyboard)
        let docked = model.screen.inWorld && (c == .chat || c == .inventory) && model.settings.style != .classic
        return OverlayButton(
            glyph: glyph(c), size: r.width, on: on, pressed: model.pressed.contains(c),
            flat: docked || (c == .inventory),
            label: c == .sneak && model.context == .riding ? String(localized: "Dismount") : nil
        )
        .opacity(model.controlOpacity(c))
        .frame(width: hit.width, height: hit.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    model.buttonDown(c)
                    if c == .jump, model.settings.style == .minimal, v.translation.height > 24, !model.swiped {
                        model.swiped = true
                        model.jumpSwipedDown()
                    }
                }
                .onEnded { _ in
                    model.swiped = false
                    model.buttonUp(c)
                }
        )
        .accessibilityElement()
        .accessibilityLabel(label(c))
        .accessibilityValue(actionTitle(c).map(Text.init) ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            model.buttonDown(c)
            model.buttonUp(c)
        }
        .accessibilityAction(named: Text("Quick actions")) {
            if c == .menu || c == .pause { model.trayOpen = true }
        }
        .position(x: hit.midX, y: hit.midY)
    }

    /// ⋮ › Edit: on-screen buttons, quick menu or controls. Tapping outside or × closes it.
    private func editChooser() -> some View {
        var targets: [EditTarget] = [.buttons, .quickMenu]
        #if canImport(UIKit)
            if CofreUI.store != nil { targets.append(.controls) }
        #endif
        return ZStack {
            Color.black.opacity(0.35)
                .contentShape(Rectangle())
                .onTapGesture { model.choosingEdit = false }
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Edit").font(.cofre(.chip)).foregroundStyle(Color.cofre.muted)
                HStack(spacing: 6) {
                    ForEach(targets) { t in
                        Button { model.edit(t) } label: {
                            VStack(spacing: 3) {
                                OverlayButton(glyph: t.glyph, size: 40)
                                Text(t.title).font(.cofre(.label)).foregroundStyle(Color.cofre.ink).fixedSize()
                            }
                            .frame(minWidth: 88, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.6))
            .overlay { Rectangle().strokeBorder(Color.white.opacity(0.35), lineWidth: 2) }
            // Pinned like a game screen's ×: right-aligned, just above the panel.
            .overlay(alignment: .topTrailing) {
                Button { model.choosingEdit = false } label: {
                    OverlayButton(glyph: .close, size: 32).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
                .alignmentGuide(.top) { $0[.bottom] - 4 }
                .alignmentGuide(.trailing) { $0[.trailing] - 6 }
            }
        }
    }

    private func tray(anchor: CGRect, size: CGSize, k: CGFloat) -> some View {
        let left = model.settings.leftHanded
        return QuickTray(
            items: model.traySettings.slots, k: k,
            on: Set(model.latchedTrayActions.keys),
            down: { action in model.trayActionDown(action) },
            up: { action in
                model.trayActionUp(action)
                model.trayOpen = false
            },
            edit: { model.chooseEdit() }
        )
        .fixedSize()
        .padding(.top, anchor.maxY + 8)
        .padding(left ? .leading : .trailing, left ? anchor.minX : size.width - anchor.maxX)
        .frame(width: size.width, height: size.height, alignment: left ? .topLeading : .topTrailing)
    }
}

#if canImport(UIKit)
    import UIKit

    /// Hosts the overlay over the game view. Touches the overlay doesn't keep fall through to the game.
    public final class TouchOverlayController: UIViewController {
        public let model: TouchOverlayModel

        public init(input: any GameInputService) {
            model = TouchOverlayModel(input: input)
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { fatalError() }

        public override func loadView() { view = PassthroughView(model: model) }

        public override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isMultipleTouchEnabled = true
            let host = UIHostingController(rootView: TouchOverlayView(model: model))
            host.view.backgroundColor = .clear
            host.view.isMultipleTouchEnabled = true
            host.safeAreaRegions = []
            addChild(host)
            host.view.frame = view.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(host.view)
            host.didMove(toParent: self)
            model.pixelsPerPoint = view.window?.screen.scale ?? 3
            model.start()
            // stdout: Air sends it to latestlog.txt while the game runs (Swift's NSLog doesn't get there).
            print("[Cofre] touch overlay ready style=\(model.settings.style.rawValue) buttons=\(model.settings.actionButtons)")
            fflush(stdout)
        }

        public override func viewSafeAreaInsetsDidChange() {
            super.viewSafeAreaInsetsDidChange()
            let i = view.safeAreaInsets
            model.insets = EdgeInsetsValue(top: i.top, left: i.left, bottom: i.bottom, right: i.right)
        }

        public override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            model.pixelsPerPoint = view.window?.screen.scale ?? model.pixelsPerPoint
        }

        deinit { MainActor.assumeIsolated { model.stop() } }
    }

    final class PassthroughView: UIView {
        let model: TouchOverlayModel
        init(model: TouchOverlayModel) {
            self.model = model
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            // Every touch counts as touch input, even ones that fall through: that's how Auto leaves controller
            // or keyboard mode while the overlay is hidden.
            if event?.type == .touches { model.touched() }
            return model.captures(point, in: bounds.size) ? super.hitTest(point, with: event) : nil
        }
    }
#endif

/// What ⋮ › Edit can open.
enum EditTarget: Identifiable {
    case buttons, quickMenu, controls
    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .buttons: "On-screen buttons"
        case .quickMenu: "Quick menu"
        case .controls: "Controls"
        }
    }

    var glyph: OverlayGlyph {
        switch self {
        case .buttons: .jump
        case .quickMenu: .moreVertical
        case .controls: .eye
        }
    }
}
