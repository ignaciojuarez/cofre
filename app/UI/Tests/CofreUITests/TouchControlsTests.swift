import XCTest
import CofreKit

@testable import CofreUI

final class TouchControlsTests: XCTestCase {
    let phone = CGSize(width: 874, height: 402)
    let phoneInsets = EdgeInsetsValue(left: 62, bottom: 21, right: 62)

    // MARK: Fade (rule U4)

    func testFadesToIdleLevelAfterThreeSecondsUnlessHeld() {
        let s = TouchControlSettings()
        XCTAssertEqual(s.opacity, 0.8)
        XCTAssertEqual(s.opacity(idleFor: 2.9, holding: false), 0.8)
        XCTAssertEqual(s.opacity(idleFor: 3, holding: false), 0.35)
        XCTAssertEqual(s.opacity(idleFor: 60, holding: true), 0.8)
        var off = s
        off.fadeWhenIdle = false
        XCTAssertEqual(off.opacity(idleFor: 60, holding: false), 0.8)
        var faint = s
        faint.opacity = 0.25
        XCTAssertEqual(faint.opacity(idleFor: 60, holding: false), 0.25, "never brighter than the user's level")
    }

    func testDefaultsMatchTheSpec() {
        let s = TouchControlSettings()
        XCTAssertEqual(s.style, .dock)
        XCTAssertEqual(s.buttonScale, 1)
        XCTAssertTrue(s.fadeWhenIdle)
        XCTAssertTrue(s.haptics)
        XCTAssertFalse(s.leftHanded)
        XCTAssertFalse(s.invertY)
        XCTAssertEqual(s.lookSensitivity, 1)
        XCTAssertFalse(s.actionButtons)
    }

    func testSettingsRoundTrip() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TouchControlsTests"))
        defaults.removePersistentDomain(forName: "TouchControlsTests")
        XCTAssertEqual(TouchControlSettings.load(defaults), TouchControlSettings())
        var s = TouchControlSettings()
        s.style = .minimal
        s.leftHanded = true
        s.opacity = 0.5
        s.actionButtons = true
        s.save(defaults)
        XCTAssertEqual(TouchControlSettings.load(defaults), s)
    }

    func testLookDeltaAppliesSensitivityAndInvertY() {
        var s = TouchControlSettings()
        s.lookSensitivity = 2
        XCTAssertTrue(s.lookDelta(dx: 1, dy: 1, pixelsPerPoint: 3) == (6, 6))
        s.invertY = true
        XCTAssertTrue(s.lookDelta(dx: 1, dy: 1, pixelsPerPoint: 3) == (6, -6))
    }

    // MARK: Visibility by mode, screen and style (rules U1, U9, U10, U13)

    func testModeAndScreenDecideWhatShows() {
        let world = GameScreenState.world, menu = GameScreenState(inWorld: false)
        XCTAssertEqual(
            TouchLayout.controls(style: .dock, screen: world, mode: .touch),
            [.stick, .jump, .sneak, .pause, .chat, .inventory])
        XCTAssertEqual(TouchLayout.controls(style: .minimal, screen: world, mode: .touch), [.stick, .jump, .menu])
        XCTAssertEqual(
            TouchLayout.controls(style: .dock, screen: world, mode: .touch, actionButtons: true),
            [.stick, .jump, .sneak, .attack, .use, .pause, .chat, .inventory])
        XCTAssertEqual(TouchLayout.controls(style: .dock, screen: menu, mode: .touch), [.keyboard, .close])
        XCTAssertEqual(TouchLayout.controls(style: .dock, screen: world, mode: .controller), [])
        XCTAssertEqual(TouchLayout.controls(style: .dock, screen: menu, mode: .keyboardMouse), [])
        XCTAssertEqual(TouchLayout.controls(style: .dock, screen: world, mode: .touch, hudHidden: true), [.pause])
        XCTAssertEqual(TouchLayout.controls(style: .minimal, screen: world, mode: .touch, hudHidden: true), [.menu])
        for style in TouchLayoutStyle.allCases {
            XCTAssertLessThanOrEqual(TouchLayout.controls(style: style, screen: world, mode: .touch).count, 6)
        }
    }

    func testContextOnlySwapsGlyphs() {
        XCTAssertEqual(TouchLayout.jumpGlyph(.walking), .jump)
        XCTAssertEqual(TouchLayout.jumpGlyph(.flying), .flyUp)
        XCTAssertEqual(TouchLayout.jumpGlyph(.swimming), .swimUp)
        XCTAssertEqual(TouchLayout.sneakGlyph(.flying), .flyDown)
        XCTAssertEqual(TouchLayout.sneakGlyph(.swimming), .swimDown)
        XCTAssertEqual(TouchLayout.sneakGlyph(.riding), .dismount)
    }

    func testAutoModeFollowsLastInputUsed() {
        var t = CofreInputModeTracker(hasController: true)
        XCTAssertEqual(t.mode, .controller, "before any input, what's connected")
        t.used(.touch)
        XCTAssertEqual(t.mode, .touch, "a paired pad doesn't hide touch once the screen is touched")
        t.used(.controller)
        XCTAssertEqual(t.mode, .controller)
        t.hasController = false
        XCTAssertEqual(t.mode, .touch, "falls back when that device leaves")
        t.hasKeyboardOrMouse = true
        t.used(.keyboardMouse)
        XCTAssertEqual(t.mode, .keyboardMouse)
    }

    // MARK: Layout

    func testScaleClampsToWindowShortSide() {
        XCTAssertEqual(TouchLayout.scale(for: phone), 1)
        XCTAssertEqual(TouchLayout.scale(for: CGSize(width: 1210, height: 834)), 1.35)
        XCTAssertEqual(TouchLayout.scale(for: CGSize(width: 667, height: 375)), 1)
        XCTAssertEqual(TouchLayout.scale(for: phone, buttonScale: 1.5), 1.5)
    }

    func testHotbarUsesGameScaleOrMinecraftsAutoRule() {
        // 874×402 pt at 3× = 2622×1206 px → auto GUI scale 5 → 910×110 px.
        let auto = TouchLayout.hotbar(in: phone, screen: .world, defaultPixelsPerPoint: 3)
        XCTAssertEqual(auto.width, 910 / 3, accuracy: 0.01)
        XCTAssertEqual(auto.maxY, phone.height)
        XCTAssertEqual(auto.midX, phone.width / 2)
        let fixed = TouchLayout.hotbar(
            in: phone, screen: GameScreenState(inWorld: true, guiScale: 2, pixelsPerPoint: 2), defaultPixelsPerPoint: 3)
        XCTAssertEqual(fixed.width, 182)
        XCTAssertEqual(fixed.height, 22)
    }

    func testControlsStayInsideSafeAreaAndOffTheMiddle() {
        let hotbar = TouchLayout.hotbar(in: phone, screen: .world, defaultPixelsPerPoint: 3)
        for style in TouchLayoutStyle.allCases {
            let f = TouchLayout.frames(
                style: style, size: phone, insets: phoneInsets, scale: 1, leftHanded: false, hotbar: hotbar)
            let safe = CGRect(x: 62, y: 0, width: phone.width - 124, height: phone.height)
            let middle = CGRect(x: phone.width / 3, y: phone.height / 3, width: phone.width / 3, height: phone.height / 3)
            for c in TouchLayout.controls(style: style, screen: .world, mode: .touch) {
                let r = try! XCTUnwrap(f[c], "\(c)")
                XCTAssertTrue(safe.contains(r), "\(style) \(c) leaves the safe area")
                XCTAssertFalse(middle.intersects(r), "\(style) \(c) sits in the middle third")
            }
        }
    }

    func testActionButtonsSitBesideJumpAndSneak() {
        let hotbar = TouchLayout.hotbar(in: phone, screen: .world, defaultPixelsPerPoint: 3)
        let f = TouchLayout.frames(
            style: .dock, size: phone, insets: phoneInsets, scale: 1, leftHanded: false,
            hotbar: hotbar, actionButtons: true)
        XCTAssertLessThan(f[.attack]!.maxX, f[.sneak]!.minX)
        XCTAssertGreaterThanOrEqual(f[.use]!.minY, f[.sneak]!.maxY)
        XCTAssertTrue(CGRect(x: 62, y: 0, width: phone.width - 124, height: phone.height).contains(f[.attack]!))
        XCTAssertTrue(CGRect(x: 62, y: 0, width: phone.width - 124, height: phone.height).contains(f[.use]!))
    }

    func testLeftHandedMirrorsEverythingButTheHotbarDock() {
        let hotbar = TouchLayout.hotbar(in: phone, screen: .world, defaultPixelsPerPoint: 3)
        let right = TouchLayout.frames(
            style: .dock, size: phone, insets: phoneInsets, scale: 1, leftHanded: false, hotbar: hotbar)
        let left = TouchLayout.frames(
            style: .dock, size: phone, insets: phoneInsets, scale: 1, leftHanded: true, hotbar: hotbar)
        for c in [TouchControl.stick, .jump, .sneak, .pause] {
            XCTAssertEqual(left[c]!.minX, phone.width - right[c]!.maxX, accuracy: 0.001, "\(c)")
            XCTAssertEqual(left[c]!.minY, right[c]!.minY)
        }
        XCTAssertEqual(left[.chat], right[.chat])
        XCTAssertEqual(left[.inventory], right[.inventory])
        XCTAssertLessThan(right[.stick]!.midX, phone.width / 2)
        XCTAssertGreaterThan(left[.stick]!.midX, phone.width / 2)
        XCTAssertEqual(TouchLayout.stickZone(size: phone, leftHanded: true).maxX, phone.width)
    }

    // The stick's strip is full height and as wide as the setting says, so a thumb there never turns the camera.
    func testStickAreaIsAFullHeightStripOfTheChosenWidth() {
        let zone = TouchLayout.stickZone(size: phone, leftHanded: false)
        XCTAssertEqual(zone, CGRect(x: 0, y: 0, width: phone.width * 0.4, height: phone.height))
        XCTAssertEqual(TouchLayout.stickZone(size: phone, leftHanded: false, fraction: 0.5).width, phone.width / 2)
        XCTAssertEqual(TouchLayout.stickZone(size: phone, leftHanded: false, fraction: 0.9).width, phone.width * 0.6)
    }

    func testLookZoneNeverOverlapsStickZone() {
        let stick = TouchLayout.stickZone(size: phone, leftHanded: false, fraction: 0.4)
        let look = TouchLayout.lookZone(size: phone, leftHanded: false, fraction: 0.4)
        XCTAssertEqual(look, CGRect(x: stick.maxX, y: 0, width: phone.width - stick.maxX, height: phone.height))
        XCTAssertFalse(look.intersects(stick))

        let leftStick = TouchLayout.stickZone(size: phone, leftHanded: true, fraction: 0.4)
        let leftLook = TouchLayout.lookZone(size: phone, leftHanded: true, fraction: 0.4)
        XCTAssertEqual(leftLook, CGRect(x: 0, y: 0, width: leftStick.minX, height: phone.height))
        XCTAssertFalse(leftLook.intersects(leftStick))
    }

    // Settings saved before a setting existed keep their values; the new one takes its default.
    func testOlderSavedSettingsKeepTheirValues() throws {
        let old = #"{"style":"minimal","buttonScale":1.2,"opacity":0.5,"fadeWhenIdle":false,"leftHanded":true,"haptics":false,"lookSensitivity":2,"invertY":true}"#
        let s = try JSONDecoder().decode(TouchControlSettings.self, from: Data(old.utf8))
        XCTAssertEqual(s.style, .minimal)
        XCTAssertEqual(s.lookSensitivity, 2)
        XCTAssertTrue(s.leftHanded)
        XCTAssertEqual(s.stickArea, 0.4)
        XCTAssertFalse(s.actionButtons)
    }

    func testHitTargetsAreAtLeast44Points() {
        let small = TouchLayout.hitRect(CGRect(x: 100, y: 100, width: 36, height: 36))
        XCTAssertEqual(small.size, CGSize(width: 44, height: 44))
        XCTAssertEqual(small.midX, 118)
        let big = CGRect(x: 0, y: 0, width: 60, height: 60)
        XCTAssertEqual(TouchLayout.hitRect(big), big)
    }

    // MARK: Gestures

    func testStickMapsToKeysWithSprintAtTheTopEdge() {
        XCTAssertEqual(StickKeys.keys(dx: 0, dy: -5, radius: 50), [], "dead zone")
        XCTAssertEqual(StickKeys.keys(dx: 0, dy: -30, radius: 50), [.w])
        XCTAssertEqual(StickKeys.keys(dx: 0, dy: -50, radius: 50), [.w, .sprint])
        XCTAssertEqual(StickKeys.keys(dx: 30, dy: -30, radius: 50), [.w, .d])
        XCTAssertEqual(StickKeys.keys(dx: -40, dy: 0, radius: 50), [.a])
        XCTAssertEqual(StickKeys.keys(dx: 0, dy: 40, radius: 50), [.s])
    }

    func testWorldTouchTapUsesHoldAttacksDragLooks() {
        var tap = WorldTouch(at: .zero, time: 0)
        XCTAssertEqual(tap.end(time: 0.1), [.use])

        var hold = WorldTouch(at: .zero, time: 0)
        XCTAssertEqual(hold.tick(time: 0.1), [])
        XCTAssertEqual(hold.tick(time: 0.3), [.attackDown])
        XCTAssertEqual(hold.move(to: CGPoint(x: 20, y: 0), time: 0.5), [.look(dx: 20, dy: 0)], "keeps breaking while looking")
        XCTAssertEqual(hold.end(time: 0.8), [.attackUp])

        // Hold to break is a setting: a shorter hold breaks sooner, and a touch under it still places.
        var quick = WorldTouch(at: .zero, time: 0, holdAfter: 0.15)
        XCTAssertEqual(quick.tick(time: 0.16), [.attackDown])
        var quickTap = WorldTouch(at: .zero, time: 0, holdAfter: 0.15)
        XCTAssertEqual(quickTap.end(time: 0.1), [.use])

        var drag = WorldTouch(at: .zero, time: 0)
        XCTAssertEqual(drag.move(to: CGPoint(x: 4, y: 0), time: 0.05), [], "under the slop")
        XCTAssertEqual(drag.move(to: CGPoint(x: 12, y: 0), time: 0.1), [.look(dx: 12, dy: 0)])
        XCTAssertEqual(drag.tick(time: 1), [], "a look never turns into a break")
        XCTAssertEqual(drag.end(time: 1.2), [])

        var lookOnly = WorldTouch(at: .zero, time: 0, lookOnly: true)
        XCTAssertEqual(lookOnly.tick(time: 1), [])
        XCTAssertEqual(lookOnly.end(time: 1), [])
        XCTAssertEqual(lookOnly.move(to: CGPoint(x: 20, y: 0), time: 1), [.look(dx: 20, dy: 0)])
    }

    func testSneakDoubleTapLocksAndNextTapUnlocks() {
        var s = SneakToggle()
        XCTAssertTrue(s.press(time: 0))
        XCTAssertTrue(s.release(time: 0.1, pressedAt: 0), "single tap releases")
        XCTAssertTrue(s.press(time: 0.2))
        XCTAssertFalse(s.release(time: 0.25, pressedAt: 0.2), "second quick tap keeps Shift down")
        XCTAssertTrue(s.locked)
        XCTAssertFalse(s.press(time: 2))
        XCTAssertTrue(s.release(time: 2.1, pressedAt: 2))
        XCTAssertFalse(s.locked)
        var held = SneakToggle()
        _ = held.press(time: 0)
        XCTAssertTrue(held.release(time: 1, pressedAt: 0), "a long hold just releases")
    }

    // MARK: Overlay model

    @MainActor
    func testButtonsSendKeys() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.buttonDown(.jump)
        m.buttonUp(.jump)
        m.buttonDown(.inventory)
        m.buttonUp(.inventory)
        m.buttonDown(.pause)
        m.buttonUp(.pause)
        XCTAssertEqual(spy.events, ["touch", "+SPACE", "-SPACE", "touch", "+E", "-E", "touch"])
        XCTAssertTrue(m.trayOpen, "⋮ opens the menu; Pause is inside it")
        m.buttonDown(.pause)
        m.buttonUp(.pause)
        XCTAssertFalse(m.trayOpen)
    }

    @MainActor
    func testActionButtonsLookOnlyWorldAndMapTapAndHoldToMouseButtons() async {
        var settings = TouchControlSettings()
        settings.actionButtons = true
        settings.holdToBreak = 0.1
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: settings)

        m.worldBegan(at: CGPoint(x: 500, y: 100), size: phone)
        m.worldMoved(to: CGPoint(x: 520, y: 100))
        m.worldEnded()
        XCTAssertEqual(spy.mouseEvents, [])
        XCTAssertEqual(spy.lookEvents, ["look(60.0,0.0)"])

        m.buttonDown(.attack)
        m.buttonUp(.attack)
        XCTAssertEqual(spy.mouseEvents, ["left+", "left-"])
        XCTAssertEqual(m.hapticTick, 0, "a tap does not use the hold-start haptic")

        m.buttonDown(.use)
        try? await Task.sleep(for: .milliseconds(200))
        m.buttonUp(.use)
        XCTAssertEqual(spy.mouseEvents, ["left+", "left-", "right+", "right-"])
        XCTAssertEqual(m.hapticTick, 1, "a hold uses the existing break haptic when it starts")
    }

    @MainActor
    func testWithTheModGesturesAreRawKeysAndVanillaKeepsTheMouse() async {
        var settings = TouchControlSettings()
        settings.holdToBreak = 0.1
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: settings)
        let p = CGPoint(x: 500, y: 100)

        // Vanilla: a tap is a right click.
        m.worldBegan(at: p, size: phone)
        m.worldEnded()
        XCTAssertEqual(spy.mouseEvents, ["right+", "right-"])
        XCTAssertFalse(spy.events.contains("+PAUSE"))

        // With Cofre Touch the game picks attack or use, so the tap is the tap key, not a click.
        spy.hasWorldTapMod = true
        spy.mouseEvents = []
        m.worldBegan(at: p, size: phone)
        m.worldEnded()
        XCTAssertEqual(spy.mouseEvents, [])
        XCTAssertEqual(spy.events.filter { $0.hasSuffix("PAUSE") }, ["+PAUSE", "-PAUSE"])

        // Holding still is the hold key for as long as the finger rests; the game picks break, eat, draw or ride.
        m.worldBegan(at: p, size: phone)
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(spy.events.last, "+SCROLL_LOCK")
        XCTAssertEqual(m.hapticTick, 1, "the hold still buzzes when it starts")
        m.worldEnded()
        XCTAssertEqual(spy.events.last, "-SCROLL_LOCK")
        XCTAssertEqual(spy.mouseEvents, [])
        m.worldBegan(at: p, size: phone)
        m.worldMoved(to: CGPoint(x: 520, y: 100))
        m.worldEnded()
        XCTAssertEqual(spy.lookEvents.count, 1)
        XCTAssertEqual(spy.events.filter { $0.hasSuffix("PAUSE") }.count, 2, "a drag sends no gesture")

        // Action buttons hold their key exactly as long as the finger; the game tells a tap from a hold.
        m.settings.actionButtons = true
        spy.events = []
        m.buttonDown(.attack)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }, ["+INSERT"])
        try? await Task.sleep(for: .milliseconds(200))
        m.buttonUp(.attack)
        m.buttonDown(.use)
        m.buttonUp(.use)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }, ["+INSERT", "-INSERT", "+PRINT_SCREEN", "-PRINT_SCREEN"])
        XCTAssertEqual(spy.mouseEvents, [])

        // Vanilla (no mod): buttons keep their mouse buttons and a world hold is the left button.
        spy.hasWorldTapMod = false
        m.buttonDown(.use)
        m.buttonUp(.use)
        XCTAssertEqual(spy.mouseEvents, ["right+", "right-"])
        m.settings.actionButtons = false
        m.worldBegan(at: p, size: phone)
        try? await Task.sleep(for: .milliseconds(200))
        m.worldEnded()
        XCTAssertEqual(spy.mouseEvents, ["right+", "right-", "left+", "left-"])
    }

    @MainActor
    func testLeavingTheWorldMidHoldReleasesTheHoldKey() async {
        var settings = TouchControlSettings()
        settings.holdToBreak = 0.1
        let spy = SpyInput()
        spy.hasWorldTapMod = true
        let m = TouchOverlayModel(input: spy, settings: settings)
        m.worldBegan(at: CGPoint(x: 500, y: 100), size: phone)
        try? await Task.sleep(for: .milliseconds(200))
        m.setScreen(GameScreenState(inWorld: false))
        XCTAssertEqual(spy.events.filter { $0.hasSuffix("SCROLL_LOCK") }, ["+SCROLL_LOCK", "-SCROLL_LOCK"])
        XCTAssertEqual(spy.mouseEvents, [], "no stray mouse release with the mod")
    }

    @MainActor
    func testInteractChipShowsTheEntityActionOnlyWithTheModInTheWorld() throws {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.touchState = TouchState(datagram: "v=1 t=entity i=1 m=empty g=survival a=sword u=trade h=trade")
        XCTAssertNil(m.hint, "vanilla can't act on it")
        spy.hasWorldTapMod = true
        XCTAssertEqual(m.hint, "trade")
        XCTAssertEqual(TouchHint.label("trade"), "Trade")
        XCTAssertEqual(TouchHint.label("something-new"), "Interact")
        m.interact()
        XCTAssertEqual(spy.events.filter { $0 != "touch" }, ["+PRINT_SCREEN", "-PRINT_SCREEN"])
        m.setScreen(GameScreenState(inWorld: false))
        XCTAssertNil(m.hint, "no chip over a game screen")
        m.setScreen(.world)
        m.touchState = TouchState(datagram: "v=1 t=entity m=sword g=survival a=sword u=use h=-")
        XCTAssertNil(m.hint, "a zombie has no extra action")
        m.touchState = nil
        XCTAssertNil(m.hint)
    }

    func testActionButtonIconsFollowTheStateAndFallBackToGeneric() throws {
        XCTAssertEqual(TouchIcon.attack(nil), .sword, "no state (vanilla): Bedrock's generic sword")
        XCTAssertEqual(TouchIcon.use(nil), .hand, "no state: interact hand")
        let mining = try XCTUnwrap(TouchState(datagram: "v=1 t=block m=pickaxe g=survival a=pickaxe u=use"))
        XCTAssertEqual(TouchIcon.attack(mining), .pickaxe)
        XCTAssertEqual(TouchIcon.use(mining), .hand, "nothing to use: generic hand")
        XCTAssertTrue(TouchIcon.isContext(mining.attackIcon))
        XCTAssertFalse(TouchIcon.isContext(mining.useIcon), "\"use\" is the generic icon")
        let eating = try XCTUnwrap(TouchState(datagram: "v=1 t=none m=food e=1 g=survival a=sword u=eat"))
        XCTAssertEqual(TouchIcon.use(eating), .eat)
        XCTAssertEqual(TouchIcon.use(eating).title, "Eat")
        let future = try XCTUnwrap(TouchState(datagram: "v=1 a=laser u=teleport"))
        XCTAssertEqual(TouchIcon.attack(future), .sword, "an icon this build doesn't know is generic")
        XCTAssertEqual(TouchIcon.use(future), .hand)
    }

    // MARK: Edit layout

    func testOldSettingsDecodeWithoutLayoutsAndNewOnesRoundTrip() throws {
        let old = Data(#"{"style":"classic","opacity":0.5,"actionButtons":true}"#.utf8)
        let s = try JSONDecoder().decode(TouchControlSettings.self, from: old)
        XCTAssertEqual(s.style, .classic)
        XCTAssertTrue(s.layouts.isEmpty)
        XCTAssertFalse(s.editLayoutRequested)
        XCTAssertNil(s.layout(for: phone))

        var custom = s
        custom.layouts["phone"] = TouchCustomLayout(placements: ["jump": ControlPlacement(x: 0.5, y: 0.5, scale: 1.5)])
        let back = try JSONDecoder().decode(TouchControlSettings.self, from: JSONEncoder().encode(custom))
        XCTAssertEqual(back, custom)
        XCTAssertEqual(back.layout(for: phone)?[.jump]?.scale, 1.5)
        XCTAssertNil(back.layout(for: CGSize(width: 1194, height: 834)), "the iPad layout is separate")

        // A layouts value this build can't read (newer format) is dropped, not the whole settings.
        let newer = Data(#"{"style":"minimal","layouts":{"phone":"v9"}}"#.utf8)
        let n = try JSONDecoder().decode(TouchControlSettings.self, from: newer)
        XCTAssertEqual(n.style, .minimal)
        XCTAssertTrue(n.layouts.isEmpty)
    }

    func testSizeClassSplitsPhoneAndPad() {
        XCTAssertEqual(TouchSizeClass.of(phone), .phone)
        XCTAssertEqual(TouchSizeClass.of(CGSize(width: 1133, height: 744)), .pad, "iPad mini landscape")
        XCTAssertEqual(TouchSizeClass.of(CGSize(width: 1376, height: 1032)), .pad)
    }

    func testClampSnapAndPlacementStayInsideTheSafeArea() {
        let safe = TouchLayout.safeArea(size: phone, insets: phoneInsets)
        XCTAssertEqual(safe, CGRect(x: 70, y: 8, width: 734, height: 365))
        XCTAssertEqual(TouchLayout.snap(CGPoint(x: 13, y: 27)), CGPoint(x: 16, y: 24))
        XCTAssertEqual(
            TouchLayout.clamp(CGRect(x: -50, y: 390, width: 60, height: 60), into: safe),
            CGRect(x: 70, y: 313, width: 60, height: 60))
        XCTAssertEqual(
            TouchLayout.clamp(CGRect(x: 0, y: 0, width: 900, height: 20), into: safe).midX, safe.midX,
            "too wide: centered")

        // Dragged into the notch: lands against the safe edge, as a fraction of the safe area.
        let p = TouchLayout.placement(
            center: CGPoint(x: 5, y: 395), side: 60, scale: 1, opacity: nil, size: phone, insets: phoneInsets)
        let f = TouchLayout.customized(
            [.jump: CGRect(x: 700, y: 300, width: 60, height: 60)], layout: TouchCustomLayout(placements: ["jump": p]),
            size: phone, insets: phoneInsets)
        XCTAssertEqual(f[.jump], CGRect(x: 70, y: 313, width: 60, height: 60))
        XCTAssertTrue(safe.contains(f[.jump]!))
    }

    func testCustomizedMovesResizesAndClampsOnlyPlacedControls() {
        let base: [TouchControl: CGRect] = [
            .jump: CGRect(x: 700, y: 300, width: 60, height: 60), .sneak: CGRect(x: 600, y: 300, width: 46, height: 46),
            .close: CGRect(x: 10, y: 10, width: 32, height: 32),
        ]
        var layout = TouchCustomLayout()
        layout[.jump] = ControlPlacement(x: 0.5, y: 0.5, scale: 2)
        layout[.close] = ControlPlacement(x: 0.9, y: 0.9)
        layout.placements["laser"] = ControlPlacement(x: 0, y: 0)
        layout[.sneak] = ControlPlacement(x: 1, y: 1, scale: 9)
        let f = TouchLayout.customized(base, layout: layout, size: phone, insets: phoneInsets)
        let safe = TouchLayout.safeArea(size: phone, insets: phoneInsets)
        XCTAssertEqual(f[.jump]!.width, 120)
        XCTAssertEqual(f[.jump]!.midX, safe.midX, accuracy: 0.01)
        XCTAssertEqual(f[.jump]!.midY, safe.midY, accuracy: 0.01)
        XCTAssertEqual(f[.sneak]!.width, 92, "scale clamps to 2×")
        XCTAssertEqual(f[.sneak]!.maxX, safe.maxX, accuracy: 0.01, "pushed back inside")
        XCTAssertEqual(f[.close], base[.close], "screen buttons follow the panel, not the layout")
    }

    func testDefaultsDontOverlapAndOverlapsAreFound() {
        let hotbar = TouchLayout.hotbar(in: phone, screen: .world, defaultPixelsPerPoint: 3)
        for style in TouchLayoutStyle.allCases {
            let shown = TouchLayout.controls(style: style, screen: .world, mode: .touch, actionButtons: true)
            let f = TouchLayout.frames(
                style: style, size: phone, insets: phoneInsets, scale: 1, leftHanded: false, hotbar: hotbar,
                actionButtons: true)
            XCTAssertEqual(TouchLayout.overlapping(f, shown: shown), [], "\(style)")
        }
        let f: [TouchControl: CGRect] = [
            .jump: CGRect(x: 0, y: 0, width: 50, height: 50), .use: CGRect(x: 40, y: 40, width: 50, height: 50),
            .sneak: CGRect(x: 50, y: 0, width: 50, height: 50),
        ]
        XCTAssertEqual(TouchLayout.overlapping(f, shown: [.jump, .use, .sneak]), [.jump, .use, .sneak])
        XCTAssertEqual(TouchLayout.overlapping(f, shown: [.jump, .sneak]), [], "touching edges don't count")
    }

    @MainActor
    func testEditModeSendsNothingCapturesEverythingAndSavesOnDone() {
        let spy = SpyInput()
        var settings = TouchControlSettings()
        settings.actionButtons = true
        let m = TouchOverlayModel(input: spy, settings: settings)
        m.insets = phoneInsets
        m.lastSize = phone
        m.beginEditing()
        XCTAssertTrue(m.editing)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }, ["+ESC", "-ESC"], "the game pauses")
        XCTAssertTrue(m.captures(CGPoint(x: 437, y: 200), in: phone), "no touch reaches the game")
        XCTAssertNil(m.hint)
        XCTAssertTrue(m.editableControls.contains(.attack))

        m.moveControl(.jump, center: CGPoint(x: 437, y: 190), in: phone)
        XCTAssertEqual(m.frames(in: phone)[.jump]!.midX, 440, accuracy: 0.6, "snapped to the 8 pt grid")
        m.setScale(.jump, 1.5, in: phone)
        XCTAssertEqual(m.frames(in: phone)[.jump]!.width, 90, accuracy: 0.01)
        m.setOpacity(.sneak, 0.5, in: phone)
        XCTAssertEqual(m.controlOpacity(.sneak), 0.5)
        XCTAssertNotNil(m.draft[.sneak], "opacity alone pins the control where it is")
        XCTAssertNil(m.settings.layout(for: phone), "nothing saved before Done")

        m.screen = GameScreenState(inWorld: false)
        m.finishEditing(save: true)
        XCTAssertFalse(m.editing)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }.suffix(2), ["+ESC", "-ESC"], "Done resumes")
        XCTAssertEqual(m.settings.layout(for: phone)?[.jump]?.scale, 1.5)

        m.beginEditing()
        m.resetLayout()
        m.finishEditing(save: true)
        XCTAssertNil(m.settings.layout(for: phone), "Reset + Done restores the style")
        TouchControlSettings().save()  // finishEditing saved to the standard defaults
    }

    @MainActor
    func testEditAsksWhatToEditAndSheetsPauseUntilClosed() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.lastSize = phone
        m.trayOpen = true
        m.chooseEdit()
        XCTAssertTrue(m.choosingEdit)
        XCTAssertFalse(m.trayOpen)
        XCTAssertFalse(m.editing, "nothing opens before a pick")
        XCTAssertTrue(spy.events.filter { $0 != "touch" }.isEmpty, "the chooser doesn't pause")
        XCTAssertTrue(m.captures(CGPoint(x: 437, y: 200), in: phone))

        m.edit(.controls)
        XCTAssertFalse(m.choosingEdit)
        XCTAssertEqual(m.editSheet, .controls)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }, ["+ESC", "-ESC"], "the game pauses under the sheet")
        m.screen = GameScreenState(inWorld: false)
        m.resumeGame()
        XCTAssertEqual(spy.events.filter { $0 != "touch" }.count, 2, "still paused while the sheet is up")
        m.editSheet = nil
        m.resumeGame()
        XCTAssertEqual(spy.events.filter { $0 != "touch" }.count, 4, "closing the sheet resumes")

        // Buttons open the layout editor; its Quick menu sheet keeps the game paused until Done.
        m.screen = .world
        m.chooseEdit()
        m.edit(.buttons)
        XCTAssertTrue(m.editing)
        XCTAssertNil(m.editSheet)
        m.screen = GameScreenState(inWorld: false)
        m.editSheet = .quickMenu
        m.editSheet = nil
        m.resumeGame()
        XCTAssertEqual(spy.events.filter { $0 != "touch" }.count, 6, "the editor is still open")
        m.finishEditing(save: false)
        XCTAssertEqual(spy.events.filter { $0 != "touch" }.count, 8)
    }

    // MARK: Game-screen buttons on the panel (Bedrock)

    func testPanelGuiPixelsBecomePoints() {
        let p = TouchLayout.panelPoints(
            TouchState.Panel(left: 30, top: 12, width: 176, height: 166), guiScale: 3, pixelsPerPoint: 3)
        XCTAssertEqual(p, CGRect(x: 30, y: 12, width: 176, height: 166))
        XCTAssertEqual(
            TouchLayout.panelPoints(TouchState.Panel(left: 0, top: 0, width: 6, height: 3), guiScale: 4, pixelsPerPoint: 2),
            CGRect(x: 0, y: 0, width: 12, height: 6))
        XCTAssertNil(TouchLayout.panelPoints(nil, guiScale: 3, pixelsPerPoint: 3))
        XCTAssertNil(TouchLayout.panelPoints(TouchState.Panel(left: 0, top: 0, width: 1, height: 1), guiScale: nil, pixelsPerPoint: 3))
    }

    func testCloseSitsAboveThePanelsTopRightAndNeverPastItsRightEdge() {
        // The owner's inventory: 176×166 GUI px at GUI scale 5 on a 3× iPhone, JEI's list to the right of the panel.
        let panel = TouchLayout.panelPoints(
            TouchState.Panel(left: 174, top: 37, width: 176, height: 166), guiScale: 5, pixelsPerPoint: 3)!
        let f = TouchLayout.screenButtons(panel: panel, size: phone, insets: phoneInsets, scale: 1)
        let close = f[.close]!
        XCTAssertEqual(close.maxX, panel.maxX, accuracy: 0.01, "right-aligned with the panel, not over JEI")
        XCTAssertEqual(close.maxY + 6, panel.minY, accuracy: 0.01)
        XCTAssertEqual(close.width, 32)
        XCTAssertLessThanOrEqual(TouchLayout.hitRect(close).maxY, panel.minY + 0.01, "its 44 pt target stays off the panel")
        let kb = f[.keyboard]!
        XCTAssertEqual(kb.minY, close.minY)
        XCTAssertLessThan(kb.maxX, close.minX, "⌨ sits toward the panel's middle")
        XCTAssertGreaterThanOrEqual(kb.minX, panel.minX)
    }

    func testTallPanelPutsCloseOnItsLeftAndFullPanelsUseTheCorner() {
        // A double chest reaches the top: no room above, so the close button goes left of the panel's top.
        let chest = CGRect(x: 290, y: 10, width: 293, height: 370)
        let f = TouchLayout.screenButtons(panel: chest, size: phone, insets: phoneInsets, scale: 1)
        XCTAssertEqual(f[.close], CGRect(x: chest.minX - 6 - 32, y: chest.minY, width: 32, height: 32))
        XCTAssertEqual(f[.keyboard], CGRect(x: chest.minX - 38, y: chest.minY + 38, width: 32, height: 32), "⌨ below it")

        // A panel filling the safe area has no outside spot: the screen's top-left corner.
        let full = CGRect(x: 70, y: 10, width: 734, height: 380)
        let corner = CGRect(x: phoneInsets.left + 8, y: 8, width: 32, height: 32)
        XCTAssertEqual(TouchLayout.screenButtons(panel: full, size: phone, insets: phoneInsets, scale: 1)[.close], corner)
        // No panel (chat, menus) or no mod: same corner, ⌨ to its right.
        let none = TouchLayout.screenButtons(panel: nil, size: phone, insets: phoneInsets, scale: 1)
        XCTAssertEqual(none[.close], corner)
        XCTAssertEqual(none[.keyboard], corner.offsetBy(dx: 38, dy: 0))
        // A sliver of a panel too narrow for both buttons is treated as none.
        let thin = CGRect(x: 400, y: 200, width: 40, height: 100)
        XCTAssertEqual(TouchLayout.screenButtons(panel: thin, size: phone, insets: phoneInsets, scale: 1)[.close], corner)
    }

    func testScreenButtonsStayInsideTheSafeAreaEverywhere() {
        let safe = CGRect(x: phoneInsets.left + 8, y: 8, width: phone.width - 140, height: phone.height - 21 - 16)
        for x in stride(from: 0.0, through: 700, by: 50) {
            for y in stride(from: 0.0, through: 300, by: 25) {
                let panel = CGRect(x: x, y: y, width: 176, height: 120)
                let f = TouchLayout.screenButtons(panel: panel, size: phone, insets: phoneInsets, scale: 1)
                XCTAssertTrue(safe.contains(f[.close]!), "close at \(panel)")
                XCTAssertTrue(safe.contains(f[.keyboard]!), "keyboard at \(panel)")
            }
        }
    }

    @MainActor
    func testKeyboardButtonOnlyWhileTypingWithTheMod() {
        let m = TouchOverlayModel(input: nil, settings: TouchControlSettings())
        m.screen = GameScreenState(inWorld: false, guiScale: 3, pixelsPerPoint: 3)
        XCTAssertEqual(m.controls, [.keyboard, .close], "vanilla can't tell, so ⌨ stays")
        m.touchState = TouchState(datagram: "v=1 g=survival s=1 k=container gs=3 p=349,118,176,166 tf=0")
        XCTAssertEqual(m.controls, [.close], "an inventory with nothing to type in")
        let close = m.frames(in: phone)[.close]!
        XCTAssertEqual(close.maxX, 525, accuracy: 0.01, "on the panel (GUI scale 3 on 3× = 1 pt per GUI px)")
        m.touchState = TouchState(datagram: "v=1 g=survival s=1 k=container gs=3 p=349,118,176,166 tf=0 xs=1")
        XCTAssertEqual(m.controls, [.keyboard, .close], "JEI's search box: focus unknown, so ⌨ stays (on the panel)")
        m.touchState = TouchState(datagram: "v=1 g=survival s=1 k=chat tf=1")
        XCTAssertEqual(m.controls, [.keyboard, .close])
        m.touchState = TouchState(datagram: "v=1 g=survival s=1 k=other tf=0")
        m.keyboardUp = true
        XCTAssertEqual(m.controls, [.keyboard, .close], "⌨ can always put the keyboard away")
    }

    func testEveryContextIconIsANineByNineDrawing() {
        for icon in TouchIcon.allCases {
            XCTAssertEqual(icon.rows.count, 9, "\(icon)")
            XCTAssertTrue(icon.rows.allSatisfy { $0.count == 9 && $0.allSatisfy { $0 == "W" || $0 == "." } }, "\(icon)")
        }
        XCTAssertEqual(Set(TouchIcon.allCases.map(\.rows)).count, TouchIcon.allCases.count, "every icon is distinct")
    }

    func testEveryIconTheModCanNameExists() {
        // Must match TouchRules in tools/cofre-touch ("none" and "use" mean the generic glyph).
        let mod = ["sword", "pickaxe", "axe", "shovel", "hoe", "shears", "hand", "open", "place", "sleep", "eat", "drink",
                   "bow", "crossbow", "trident", "shield", "spyglass", "horn", "brush", "spear", "bucket", "bonemeal",
                   "fire", "egg", "throw", "fish", "lead", "tag", "trade", "ride", "feed"]
        XCTAssertEqual(Set(mod), Set(TouchIcon.allCases.map(\.rawValue)))
    }

    @MainActor
    func testQuickTrayHideHUDTogglesF1AndLeavesOnlyPause() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.trayOpen = true
        m.select(.hideHUD)
        XCTAssertFalse(m.trayOpen)
        XCTAssertTrue(m.hudHidden)
        XCTAssertEqual(m.controls, [.pause])
        XCTAssertEqual(m.opacity, 0.3)
        XCTAssertTrue(spy.events.contains("+F1"))
        // ⋮ is the only button left, so it brings the HUD back instead of opening the menu.
        m.buttonDown(.pause)
        m.buttonUp(.pause)
        XCTAssertFalse(m.hudHidden)
        XCTAssertFalse(m.trayOpen)
    }

    @MainActor
    func testHitTestingOwnsTheWorldAndPassesMenusThrough() {
        let m = TouchOverlayModel(input: nil, settings: TouchControlSettings())
        m.insets = phoneInsets
        m.pixelsPerPoint = 3
        let hotbar = m.hotbar(in: phone)
        XCTAssertTrue(m.captures(CGPoint(x: hotbar.midX, y: hotbar.midY), in: phone), "the overlay picks hotbar slots")
        XCTAssertTrue(m.captures(CGPoint(x: phone.width / 2, y: phone.height / 2), in: phone), "the world is ours")
        m.screen = GameScreenState(inWorld: false)
        XCTAssertFalse(m.captures(CGPoint(x: phone.width / 2, y: phone.height / 2), in: phone), "menus go to the game")
        let close = m.frames(in: phone)[.close]!
        XCTAssertTrue(m.captures(CGPoint(x: close.midX, y: close.midY), in: phone))
        m.screen = .world
        m.mode = .controller
        XCTAssertFalse(m.captures(CGPoint(x: phone.width / 2, y: phone.height / 2), in: phone))
    }

    @MainActor
    func testHotbarTapPicksTheSlotAndNothingElse() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.pixelsPerPoint = 3
        let hotbar = m.hotbar(in: phone)
        let third = CGPoint(x: hotbar.minX + hotbar.width * 2.5 / 9, y: hotbar.midY)
        XCTAssertEqual(TouchLayout.hotbarSlot(at: third, in: hotbar), 2)
        m.worldBegan(at: third, size: phone)
        XCTAssertNil(m.world, "a hotbar tap doesn't look, use or attack")
        XCTAssertTrue(spy.events.contains("+3"))
        m.worldEnded()
        XCTAssertFalse(m.touchOnHotbar)
        XCTAssertNil(TouchLayout.hotbarSlot(at: CGPoint(x: hotbar.midX, y: hotbar.minY - 1), in: hotbar))
    }

    @MainActor
    func testLeavingTouchModeReleasesHeldKeys() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        m.buttonDown(.jump)
        m.setMode(.controller)
        XCTAssertEqual(spy.events.last, "-SPACE")
        XCTAssertTrue(m.controls.isEmpty)
    }

    func testQuickTrayDefaultsAndCodableRoundTrip() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TouchTrayTests"))
        defaults.removePersistentDomain(forName: "TouchTrayTests")
        let tray = QuickTraySettings()
        XCTAssertEqual(tray.slots.compactMap { $0?.id }, ["view", "players", "swap", "drop", "debug", "keyboard"])
        // A saved tray still on the old defaults (Hide HUD) moves to the new ones; edited trays don't.
        var old = tray
        old.slots[3] = QuickTrayCatalog.action(id: .hud)
        old.save(defaults)
        XCTAssertEqual(QuickTraySettings.load(defaults), tray)
        var edited = tray
        edited.slots[0] = QuickTrayAction(id: "custom-slot", label: "Map", keys: [.f3], mode: .toggle)
        edited.custom = [QuickTrayAction(id: "mine", label: "Mining", keys: [.f3, .g])]
        edited.save(defaults)
        XCTAssertEqual(QuickTraySettings.load(defaults), edited)
        defaults.set(try JSONEncoder().encode(["view", "debug"]), forKey: QuickTraySettings.key)
        XCTAssertEqual(QuickTraySettings.load(defaults).slots[0]?.id, "view")
        XCTAssertEqual(QuickTraySettings.load(defaults).slots[1]?.id, "debug")
    }

    @MainActor
    func testQuickTrayChordReleasesInReverseOrder() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        let action = QuickTrayAction(id: "chunks", label: "Chunks", keys: [.f3, .g], mode: .hold)
        m.trayActionDown(action)
        m.trayActionUp(action)
        XCTAssertEqual(spy.events, ["touch", "+F3", "+G", "-G", "-F3"])
    }

    @MainActor
    func testQuickTrayToggleAutoReleasesWhenOverlayStops() {
        let spy = SpyInput()
        let m = TouchOverlayModel(input: spy, settings: TouchControlSettings())
        let action = QuickTrayAction(id: "map", label: "Map", keys: [.f3], mode: .toggle)
        m.trayActionDown(action)
        XCTAssertEqual(m.latchedTrayActions["map"]?.id, "map")
        m.releaseAll()
        XCTAssertTrue(m.latchedTrayActions.isEmpty)
        XCTAssertEqual(spy.events.suffix(1), ["-F3"])
    }

    func testQuickTrayResetKeepsCustomKeys() {
        var tray = QuickTraySettings(custom: [QuickTrayAction(id: "mine", label: "Mine", keys: [.f3])])
        tray.slots[0] = nil
        tray.reset()
        XCTAssertEqual(tray.custom.map(\.id), ["mine"])
        XCTAssertEqual(tray.slots[0]?.id, "view")
    }
}

private final class SpyInput: GameInputService {
    var events: [String] = []
    var mouseEvents: [String] = []
    var lookEvents: [String] = []
    var hasWorldTapMod = false
    func press(_ key: CofreInputKey) { events.append("+\(key.rawValue)") }
    func release(_ key: CofreInputKey) { events.append("-\(key.rawValue)") }
    func noteTouchInput() { events.append("touch") }
    func mouseButton(_ button: CofreMouseButton, down: Bool) {
        let name: String
        switch button {
        case .left: name = "left"
        case .right: name = "right"
        case .middle: name = "middle"
        }
        mouseEvents.append(name + (down ? "+" : "-"))
    }
    func look(deltaX: Float, deltaY: Float) { lookEvents.append("look(\(deltaX),\(deltaY))") }
}
