// WinterApp — snowfall on your Mac desktop, on every display you have connected.
// Flakes drift down in three soft layers and that is all they do: nothing piles up anywhere. By default the
// snow falls in front of everything; "Snow Behind Windows" in the menu sends the bigger flakes behind them.
// Based on WinterIsComing by Shi Yike (MIT): https://github.com/yike-shi/WINTER_IS_COMING
// Build: swiftc -O WinterApp.swift -o WinterApp
// Run:   ./WinterApp   (a ❄︎ icon appears in the menu bar: pause / snow amount / behind windows / fairy lights / quit)

import Cocoa
import SpriteKit

// MARK: - Settings (feel free to tweak)

enum Cfg {
    static let amounts = [("Light", 120), ("Medium", 260), ("Heavy", 500)]   // choices in the Snow Amount menu
    static var targetFlakes = 260            // number of flakes falling at the same time
    static let fallSpeed: CGFloat = 1.5      // falling speed multiplier (bigger = faster)
    static let fadeTime: CGFloat = 0.8       // new flakes fade in, and surplus ones fade out, over this long (s)
    static let spawnPerFrame = 6             // new flakes per frame at most
    static let inFrontFraction: CGFloat = 1  // with Snow Behind Windows on: share of the smallest flakes that still fall in front (0...1)
    static let pollInterval = 1.0 / 30.0     // how often window positions are checked (s)
    static let lightSpacing: CGFloat = 22    // distance between fairy light bulbs
    static let lightSpan: CGFloat = 120      // distance between the points where the wire is "hooked"
    static let lightSag: CGFloat = 9         // how far the wire droops between hooks
    static let lightInset: CGFloat = 14      // keep clear of the window's rounded corners
    static let bulbGlow: CGFloat = 19        // size of a bulb's soft glow
    static let bulbCore: CGFloat = 5.5       // size of a bulb's bright center
}

// Three depth layers: far = small, faint, slow; near = big, bright, fast
struct Layer {
    let size: ClosedRange<CGFloat>
    let speed: ClosedRange<CGFloat>
    let alpha: ClosedRange<CGFloat>
    let sway: ClosedRange<CGFloat>
    let wind: CGFloat
    let z: CGFloat
}

let layers: [Layer] = [
    Layer(size: 1.8...3.0, speed: 22...38,  alpha: 0.30...0.50, sway: 5...10,  wind: 0.5, z: 1),
    Layer(size: 3.0...4.8, speed: 40...65,  alpha: 0.60...0.80, sway: 9...16,  wind: 0.8, z: 2),
    Layer(size: 4.8...7.5, speed: 70...105, alpha: 0.85...1.00, sway: 14...24, wind: 1.1, z: 7),
]

@inline(__always) func rnd(_ a: CGFloat, _ b: CGFloat) -> CGFloat { CGFloat.random(in: a...b) }

// Soft round flake texture: solid center, fading edge
@MainActor func makeFlakeTexture() -> SKTexture {
    let s: CGFloat = 64
    let img = NSImage(size: NSSize(width: s, height: s), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let colors = [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1.0),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.6),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
        ] as CFArray
        let locs: [CGFloat] = [0, 0.45, 1]
        guard let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) else { return false }
        let c = CGPoint(x: s / 2, y: s / 2)
        ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: s / 2, options: [])
        return true
    }
    return SKTexture(image: img)
}

// MARK: - Flake

@MainActor final class Flake {
    let node: SKSpriteNode
    var fall: CGFloat = 40       // falling speed (px/s)
    var size: CGFloat = 4
    var alpha: CGFloat = 1       // its own brightness, before a window hides any of it
    var swayAmp: CGFloat = 0
    var swayFreq: CGFloat = 1
    var phase: CGFloat = 0
    var windFactor: CGFloat = 1
    var inFront = false          // true = always in front of windows, false = can pass behind them
    var presence: CGFloat = 0    // 0 → 1 while a new flake fades in, back to 0 while a surplus one fades out
    var shown: CGFloat = -1      // the opacity its node has right now; -1 = not set yet

    init(texture: SKTexture) { node = SKSpriteNode(texture: texture) }
}

// MARK: - Fairy lights

/// One glowing bulb: a soft colored glow with a brighter center that twinkles
@MainActor final class Bulb {
    let glow: SKSpriteNode
    let core: SKSpriteNode
    let phase = rnd(0, 6.28)
    let speed = rnd(1.2, 3.0)
    var pos = CGPoint.zero

    init(texture: SKTexture, color: NSColor) {
        glow = SKSpriteNode(texture: texture)
        glow.color = color
        glow.colorBlendFactor = 1
        glow.size = CGSize(width: Cfg.bulbGlow, height: Cfg.bulbGlow)
        core = SKSpriteNode(texture: texture)
        core.color = color.blended(withFraction: 0.2, of: .white) ?? color   // keep the center colorful
        core.colorBlendFactor = 1
        core.size = CGSize(width: Cfg.bulbCore, height: Cfg.bulbCore)
        core.zPosition = 0.1
    }

    /// reveal goes 0 → 1 as the bulb lights up after being hung
    func twinkle(_ t: CGFloat, reveal: CGFloat) {
        let k = 0.75 + 0.25 * sin(t * speed + phase)
        glow.alpha = 0.8 * k * reveal
        core.alpha = (0.85 + 0.15 * k) * reveal
    }
}

/// A string of fairy lights hanging just below the top edge of one window
@MainActor final class LightString {
    static let colors: [NSColor] = [
        NSColor(calibratedRed: 1.00, green: 0.10, blue: 0.12, alpha: 1),   // red
        NSColor(calibratedRed: 1.00, green: 0.62, blue: 0.00, alpha: 1),   // amber
        NSColor(calibratedRed: 0.05, green: 0.95, blue: 0.20, alpha: 1),   // green
        NSColor(calibratedRed: 0.10, green: 0.42, blue: 1.00, alpha: 1),   // blue
        NSColor(calibratedRed: 1.00, green: 0.15, blue: 0.62, alpha: 1),   // pink
    ]
    let node = SKNode()
    let wire = SKShapeNode()
    var bulbs: [Bulb] = []
    var rect = CGRect.null
    var hungAt: CGFloat = 0      // when this string was hung up
    var swing: CGFloat = 0       // extra droop while it bounces
    var sway: CGFloat = 0        // sideways swing of the bulbs
    static let swingTime: CGFloat = 1.4

    func animating(_ t: CGFloat) -> Bool { t - hungAt < LightString.swingTime }

    /// Just after being hung, the string bounces and the bulbs swing, then settle down (a damped wobble)
    func updateSwing(_ t: CGFloat) {
        let tau = t - hungAt
        guard tau < LightString.swingTime else { swing = 0; sway = 0; return }
        let e = exp(-4.0 * tau)
        swing = 0.9 * e * sin(13 * tau)
        sway = 3.5 * e * sin(9.5 * tau)
    }

    /// Bulbs light up one after another from left to right as the string is hung
    func reveal(_ i: Int, _ t: CGFloat) -> CGFloat {
        max(0, min(1, (t - hungAt - CGFloat(i) * 0.015) / 0.08))
    }

    init(parent: SKNode) {
        wire.strokeColor = NSColor(calibratedWhite: 0.12, alpha: 0.85)
        wire.lineWidth = 1.2
        node.zPosition = 5.5
        node.addChild(wire)
        parent.addChild(node)
    }

    /// Height of the wire at x: it droops between hooks like a real string of lights
    func wireY(_ x: CGFloat) -> CGFloat {
        let x0 = rect.minX + Cfg.lightInset
        let w = max(1, rect.width - 2 * Cfg.lightInset)
        let span = w / max(1, (w / Cfg.lightSpan).rounded())
        let f = max(0, min(1, ((x - x0) / span).truncatingRemainder(dividingBy: 1)))
        return rect.maxY - 3 - Cfg.lightSag * (1 + swing) * sin(.pi * f)
    }

    /// Follow the window; new bulbs are only made when its width changes
    func place(in r: CGRect, texture: SKTexture) {
        let w = max(0, r.width - 2 * Cfg.lightInset)
        let count = max(2, Int(w / Cfg.lightSpacing))
        rect = r
        if bulbs.count != count {
            for b in bulbs { b.glow.removeFromParent(); b.core.removeFromParent() }
            bulbs = (0..<count).map { Bulb(texture: texture, color: LightString.colors[$0 % LightString.colors.count]) }
            for b in bulbs { node.addChild(b.glow); node.addChild(b.core) }
        }
        for (i, b) in bulbs.enumerated() {
            let x = r.minX + Cfg.lightInset + (CGFloat(i) + 0.5) * w / CGFloat(bulbs.count)
            let dx = sway * (0.6 + 0.4 * sin(b.phase))      // each bulb swings a little differently
            b.pos = CGPoint(x: x + dx, y: wireY(x) - 4)     // bulbs hang just under the wire
            b.glow.position = b.pos
            b.core.position = b.pos
        }
    }

    /// Redraw the wire and hide the parts that are behind a window in front
    func applyVisibility(hidden: (CGPoint) -> Bool) {
        let p = CGMutablePath()
        var pen = false
        var x = rect.minX + Cfg.lightInset * 0.5
        while x <= rect.maxX - Cfg.lightInset * 0.5 {
            let pt = CGPoint(x: x, y: wireY(x))
            if hidden(pt) { pen = false }
            else if pen { p.addLine(to: pt) }
            else { p.move(to: pt); pen = true }
            x += 4
        }
        wire.path = p
        for b in bulbs {
            let h = hidden(b.pos)
            b.glow.isHidden = h
            b.core.isHidden = h
        }
    }

    func remove() { node.removeFromParent() }
}

// MARK: - Menu choices (remembered between launches, shared by every display)

enum Prefs {
    static var lightsOn = UserDefaults.standard.bool(forKey: "fairyLights") {            // off by default
        didSet { UserDefaults.standard.set(lightsOn, forKey: "fairyLights") }
    }
    static var behindWindows = UserDefaults.standard.bool(forKey: "behindWindows") {     // off by default: snow falls in front of everything
        didSet { UserDefaults.standard.set(behindWindows, forKey: "behindWindows") }
    }
    /// Window positions are only needed to hide snow behind windows or to hang lights on them
    static var needsWindows: Bool { lightsOn || behindWindows }
}

// MARK: - Windows on screen

/// Frames of every normal window, front to back, in screen coordinates (origin at the bottom-left corner of
/// the main display, y going up). Read at most once per poll and shared by the scenes of all displays.
enum WindowList {
    static var windows: [(id: Int, rect: CGRect)] = []
    static var stamp: TimeInterval = 0
    static let myPID = getpid()

    static func current() -> [(id: Int, rect: CGRect)] {
        let now = ProcessInfo.processInfo.systemUptime
        if now - stamp < Cfg.pollInterval * 0.5 { return windows }
        stamp = now
        windows.removeAll(keepingCapacity: true)
        // macOS reports window bounds with the origin at the top-left of the main display, so flip y
        let H = NSScreen.screens.first?.frame.height ?? 0
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return windows }
        for w in info {
            guard let layerN = w[kCGWindowLayer as String] as? NSNumber, layerN.intValue == 0,
                  let pidN = w[kCGWindowOwnerPID as String] as? NSNumber, pidN.int32Value != myPID,
                  let numN = w[kCGWindowNumber as String] as? NSNumber,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let b = CGRect(dictionaryRepresentation: bd as CFDictionary) else { continue }
            let alpha = (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            if alpha < 0.05 || b.width < 80 || b.height < 40 { continue }
            windows.append((id: numN.intValue, rect: CGRect(x: b.minX, y: H - b.maxY, width: b.width, height: b.height)))
        }
        return windows
    }
}

// MARK: - Scene (one per display)

final class SnowScene: SKScene {
    var flakes: [Flake] = []
    var order: [(id: Int, rect: CGRect)] = []    // this display's windows from front to back, in scene coordinates
    var tex: SKTexture?
    var lastT: TimeInterval = 0
    var pollAcc: CGFloat = 0
    var t: CGFloat = 0
    let world = SKNode()
    var lights: [Int: LightString] = [:]
    var screenOrigin = CGPoint.zero              // bottom-left corner of this display, in screen coordinates
    var share: CGFloat = 1                       // this display's area compared with the main display's

    /// Flakes this display should have: the main display gets the chosen amount, and the others get
    /// more or fewer by their size, so the snow is equally thick everywhere
    var wanted: Int { max(1, Int((CGFloat(Cfg.targetFlakes) * share).rounded())) }

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        tex = makeFlakeTexture()
        addChild(world)
        pollWindows()
        for _ in 0..<wanted { addFlake() }
    }

    // MARK: Flakes

    /// A new flake appears somewhere on screen and fades in, so the snow never arrives in a row
    func addFlake() {
        guard let tex = tex else { return }
        let f = Flake(texture: tex)
        seed(f, y: rnd(0, size.height))
        f.node.alpha = 0
        world.addChild(f.node)
        flakes.append(f)
    }

    /// Give a flake a fresh layer, size and speed and put it above the top of the screen (or at height y)
    func seed(_ f: Flake, y: CGFloat? = nil) {
        let r = CGFloat.random(in: 0...1)
        let li = r < 0.40 ? 0 : (r < 0.68 ? 1 : 2)   // 40% far, 28% middle, 32% near
        let L = layers[li]
        f.inFront = li == 0 && CGFloat.random(in: 0...1) < Cfg.inFrontFraction
        f.size = CGFloat.random(in: L.size)
        f.fall = CGFloat.random(in: L.speed) * Cfg.fallSpeed
        f.swayAmp = CGFloat.random(in: L.sway)
        f.swayFreq = rnd(0.6, 1.6)
        f.phase = rnd(0, 6.28)
        f.windFactor = L.wind
        f.alpha = CGFloat.random(in: L.alpha)
        f.shown = -1
        f.node.size = CGSize(width: f.size * 2.2, height: f.size * 2.2)
        f.node.zPosition = L.z
        f.node.position = CGPoint(x: rnd(-40, size.width + 40), y: y ?? size.height + rnd(2, 30))
    }

    /// How much of a flake shows past the windows: 1 = clear of every window, 0 = fully behind one.
    /// It fades over its own width as it crosses a window's edge instead of popping in and out.
    func visibility(at p: CGPoint, radius r: CGFloat) -> CGFloat {
        var v: CGFloat = 1
        for item in order {
            let w = item.rect
            // distance to the window's edge: positive outside the window, negative inside it
            let d = max(max(w.minX - p.x, p.x - w.maxX), max(w.minY - p.y, p.y - w.maxY))
            if d >= r { continue }
            if d <= -r { return 0 }
            v = min(v, (d + r) / (2 * r))
        }
        return v
    }

    func stepFlakes(_ dt: CGFloat) {
        // A few sines at different frequencies add up to gusty wind. It follows the system clock
        // (not this scene's own time), so the gusts blow the same way on every display.
        let c = CGFloat(lastT)
        let wind = 14 * sin(c * 0.11) + 9 * sin(c * 0.37 + 1.3) + 6 * sin(c * 0.9 + 0.4)
        let W = size.width
        let hide = Prefs.behindWindows && !order.isEmpty
        let fade = dt / Cfg.fadeTime
        let wanted = self.wanted
        var i = flakes.count - 1
        while i >= 0 {
            let f = flakes[i]
            var p = f.node.position
            let sway = sin(t * f.swayFreq + f.phase) * f.swayAmp
            p.x += (wind * f.windFactor + sway) * dt
            p.y -= f.fall * dt
            if p.x < -40 { p.x += W + 80 } else if p.x > W + 40 { p.x -= W + 80 }

            if p.y < -20 {
                seed(f)                           // fell off the bottom of the screen: start again at the top
                p = f.node.position
            } else {
                f.node.position = p
            }

            // Flakes beyond the wanted amount fade out and leave; new ones fade in
            if i >= wanted {
                f.presence -= fade
                if f.presence <= 0 {
                    f.node.removeFromParent()
                    flakes.swapAt(i, flakes.count - 1)
                    flakes.removeLast()
                    i -= 1
                    continue
                }
            } else if f.presence < 1 {
                f.presence = min(1, f.presence + fade)
            }

            var a = f.alpha * f.presence
            if hide && !f.inFront { a *= visibility(at: p, radius: f.size) }
            if a != f.shown {
                f.shown = a
                f.node.isHidden = a <= 0
                f.node.alpha = a
            }
            i -= 1
        }

        // Top up flakes a few at a time
        let deficit = min(Cfg.spawnPerFrame, wanted - flakes.count)
        if deficit > 0 { for _ in 0..<deficit { addFlake() } }
    }

    // MARK: Per-frame update

    override func update(_ currentTime: TimeInterval) {
        if lastT == 0 { lastT = currentTime }
        let dt = CGFloat(max(0, min(currentTime - lastT, 1.0 / 20.0)))
        lastT = currentTime
        t += dt
        pollAcc += dt
        if Double(pollAcc) >= Cfg.pollInterval {
            pollAcc = 0
            pollWindows()
        }
        stepFlakes(dt)
        if Prefs.lightsOn {
            if lights.values.contains(where: { $0.animating(t) }) { updateLights() }   // smooth swing, every frame
            for s in lights.values {
                for (i, b) in s.bulbs.enumerated() { b.twinkle(t, reveal: s.reveal(i, t)) }
            }
        }
    }

    // MARK: Windows

    /// Pick out the windows on this display and move them into the scene's coordinates
    func pollWindows() {
        var newOrder: [(id: Int, rect: CGRect)] = []
        if Prefs.needsWindows {
            let bounds = CGRect(origin: .zero, size: size)
            for w in WindowList.current() {
                let r = w.rect.offsetBy(dx: -screenOrigin.x, dy: -screenOrigin.y)
                if r.intersects(bounds) { newOrder.append((id: w.id, rect: r)) }
            }
        }
        order = newOrder
        updateLights()
    }

    // MARK: Fairy lights

    /// Hang a string of lights on every window, following it when it moves
    func updateLights() {
        guard Prefs.lightsOn, let tex = tex else {
            for s in lights.values { s.remove() }
            lights.removeAll()
            return
        }
        var alive = Set<Int>()
        for (i, item) in order.enumerated() {
            alive.insert(item.id)
            let s: LightString
            if let existing = lights[item.id] { s = existing } else {
                s = LightString(parent: world)
                s.hungAt = t
                lights[item.id] = s
            }
            if s.rect != item.rect || s.animating(t) {
                s.updateSwing(t)
                s.place(in: item.rect, texture: tex)
            }
            s.applyVisibility { pt in
                if pt.y > self.size.height { return true }
                for j in 0..<i where self.order[j].rect.contains(pt) { return true }
                return false
            }
        }
        for (id, s) in lights where !alive.contains(id) {
            s.remove()
            lights[id] = nil
        }
    }
}

// MARK: - A see-through window over each display + the menu bar icon

final class OverlayWindow: NSPanel {
    // Stop macOS from pushing the window below the menu bar
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The snow on one display: a transparent window that covers it, with a scene of its own
final class Overlay {
    let displayID: CGDirectDisplayID
    let window: OverlayWindow
    let view: SKView
    let scene: SnowScene

    init(displayID: CGDirectDisplayID, frame: NSRect, share: CGFloat) {
        let window = OverlayWindow(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true          // clicks pass straight through
        window.level = .floating                  // above normal windows, below the Dock and menu bar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let view = SKView(frame: NSRect(origin: .zero, size: frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true
        let scene = SnowScene(size: frame.size)
        scene.scaleMode = .resizeFill
        scene.screenOrigin = frame.origin
        scene.share = share
        view.presentScene(scene)
        window.contentView = view
        window.setFrame(frame, display: true)

        self.displayID = displayID
        self.window = window
        self.view = view
        self.scene = scene
    }

    /// Keep covering the display after it was moved or changed its resolution
    func fit(_ frame: NSRect, share: CGFloat) {
        scene.screenOrigin = frame.origin
        scene.share = share
        if window.frame != frame { window.setFrame(frame, display: true) }
    }

    var stalled: Bool { view.isPaused || scene.isPaused }

    func pause() {
        scene.isPaused = true
        view.isPaused = true
        window.orderOut(nil)
    }

    func resume() {
        scene.lastT = 0                       // don't count the time asleep as one huge frame
        scene.isPaused = false                // SpriteKit pauses the scene too when the view is paused
        view.isPaused = false
        window.orderFrontRegardless()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var overlays: [Overlay] = []    // one per display
    var statusItem: NSStatusItem!
    var pauseItem: NSMenuItem!
    var behindItem: NSMenuItem!
    var lightsItem: NSMenuItem!
    var amountItems: [NSMenuItem] = []
    var userPaused = false          // paused from the menu (SpriteKit's own isPaused also changes on sleep, so we can't rely on it)
    var sessionActive = true        // false while the screen is locked or another user is logged in

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Remember the snow amount between launches
        let saved = UserDefaults.standard.integer(forKey: "snowAmount")
        if Cfg.amounts.contains(where: { $0.1 == saved }) { Cfg.targetFlakes = saved }

        syncScreens()
        setupMenu()
        NotificationCenter.default.addObserver(self, selector: #selector(syncScreens),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // Stop rendering while the display sleeps or the screen is locked; otherwise SpriteKit
        // logs "no drawables available" because nothing is being shown.
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            ws.addObserver(self, selector: #selector(suspendRendering), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            ws.addObserver(self, selector: #selector(wakeUp), name: name, object: nil)
        }
        ws.addObserver(self, selector: #selector(sessionResigned), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(sessionBecameActive), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)

        // Safety net: every 2 seconds, if the snow should be falling but rendering is still stopped
        // (a missed wake-up notification, a display that came back differently...), start it again.
        Timer.scheduledTimer(timeInterval: 2, target: self, selector: #selector(checkRendering), userInfo: nil, repeats: true)
    }

    /// Give every display its own snow: new displays get an overlay, displays that moved or changed
    /// size keep theirs, and the overlay of a display that was unplugged goes away
    @objc func syncScreens() {
        let screens = NSScreen.screens
        guard let main = screens.first else { return }
        let mainArea = max(1, main.frame.width * main.frame.height)
        var current: [Overlay] = []
        for screen in screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let id = number.uint32Value
            let frame = screen.frame
            let share = frame.width * frame.height / mainArea
            if let o = overlays.first(where: { $0.displayID == id }) {
                o.fit(frame, share: share)
                current.append(o)
            } else {
                let o = Overlay(displayID: id, frame: frame, share: share)
                if userPaused { o.pause() } else { o.window.orderFrontRegardless() }
                current.append(o)
            }
        }
        for o in overlays where !current.contains(where: { $0 === o }) {
            o.view.isPaused = true
            o.window.close()
        }
        overlays = current
    }

    @objc func suspendRendering() {
        for o in overlays { o.view.isPaused = true }
    }

    @objc func sessionResigned() {
        sessionActive = false
        suspendRendering()
    }

    @objc func sessionBecameActive() {
        sessionActive = true
        wakeUp()
    }

    /// Back from sleep or the lock screen: resume now, and once more a moment later,
    /// because the displays are sometimes still being set up when the first notification arrives
    @objc func wakeUp() {
        resumeRendering()
        perform(#selector(resumeRendering), with: nil, afterDelay: 1.5)
    }

    @objc func resumeRendering() {
        // Stay paused if the user paused snow from the menu, or while the screen is locked
        guard !userPaused, sessionActive, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        syncScreens()                         // the displays may have changed while asleep (e.g. a monitor unplugged)
        for o in overlays { o.resume() }
    }

    @objc func checkRendering() {
        guard overlays.contains(where: { $0.stalled }) else { return }
        resumeRendering()
    }

    func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "❄︎"
        let menu = NSMenu()

        pauseItem = NSMenuItem(title: "Pause Snow", action: #selector(togglePause), keyEquivalent: "p")
        pauseItem.target = self
        menu.addItem(pauseItem)

        let amount = NSMenuItem(title: "Snow Amount", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (title, n) in Cfg.amounts {
            let it = NSMenuItem(title: title, action: #selector(setAmount(_:)), keyEquivalent: "")
            it.target = self
            it.tag = n
            it.state = (n == Cfg.targetFlakes) ? .on : .off
            sub.addItem(it)
            amountItems.append(it)
        }
        amount.submenu = sub
        menu.addItem(amount)

        behindItem = NSMenuItem(title: "Snow Behind Windows", action: #selector(toggleBehind), keyEquivalent: "b")
        behindItem.target = self
        behindItem.state = Prefs.behindWindows ? .on : .off
        menu.addItem(behindItem)

        lightsItem = NSMenuItem(title: "Fairy Lights ✨", action: #selector(toggleLights), keyEquivalent: "l")
        lightsItem.target = self
        lightsItem.state = Prefs.lightsOn ? .on : .off
        menu.addItem(lightsItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    @objc func togglePause() {
        userPaused.toggle()
        if userPaused {
            for o in overlays { o.pause() }
            pauseItem.title = "Resume Snow"
        } else {
            pauseItem.title = "Pause Snow"
            resumeRendering()
        }
    }

    @objc func setAmount(_ sender: NSMenuItem) {
        Cfg.targetFlakes = sender.tag
        UserDefaults.standard.set(sender.tag, forKey: "snowAmount")
        for it in amountItems { it.state = (it === sender) ? .on : .off }
    }

    @objc func toggleBehind() {
        Prefs.behindWindows.toggle()
        behindItem.state = Prefs.behindWindows ? .on : .off
        for o in overlays { o.scene.pollWindows() }
    }

    @objc func toggleLights() {
        Prefs.lightsOn.toggle()
        lightsItem.state = Prefs.lightsOn ? .on : .off
        for o in overlays { o.scene.pollWindows() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // no Dock icon
app.run()
