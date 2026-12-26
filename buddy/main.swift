// claude-buddy: a small creature that pops up next to the cursor and stays until you react.
//
//   claude-buddy --kind question|done --assets <dir> [--url <link>] [--app <bundle id>]
//
// Prints "shown", or "busy" if another buddy is on screen: there is never more than one, whoever
// starts it. Then prints one word when it goes: clicked, dismissed (right-click), away (cursor left) or closed
// (stdin was closed by claude-ping). Uses no special macOS permissions.
import AppKit

// MARK: - Behaviour (pure, covered by --selftest)

struct Tuning {
    static let canvas: CGFloat = 160        // points; the art is a 160 x 160 pixel grid
    static let calmZone: CGFloat = 40       // no zooming this close to the buddy
    static let awayFraction: CGFloat = 1.0 / 3
    static let smallest: CGFloat = 0.35
    static let stiffness: CGFloat = 170
    static let damping: CGFloat = 11        // underdamped, so it wobbles
    static let velocityKick: CGFloat = 0.012
    static let velocitySmoothing: CGFloat = 0.035  // seconds; evens out the jitter of a real mouse
    static let cursorGap: CGFloat = 10
    static let hoverScale: CGFloat = 1.12
    static let hoverHop: CGFloat = 2.8      // push when the cursor arrives, so it hops instead of just growing
    static let hoverSpeed: Double = 2.2     // how much faster the animation runs while excited
}

struct Spring {
    var scale: CGFloat = 1
    var velocity: CGFloat = 0
    var away: CGFloat = 0  // smoothed

    static func target(distance d: CGFloat, limit: CGFloat) -> CGFloat {
        if d <= Tuning.calmZone { return 1 }
        let t = min(1, (d - Tuning.calmZone) / max(1, limit - Tuning.calmZone))
        return 1 - (1 - Tuning.smallest) * t
    }

    static func goal(distance d: CGFloat, limit: CGFloat, hovered: Bool) -> CGFloat {
        hovered ? Tuning.hoverScale : target(distance: d, limit: limit)
    }

    /// The cursor has just arrived. Skipped while it is still big from the last time, so it cannot be pumped up.
    mutating func hop() { if scale < 1.04 { velocity = max(velocity, Tuning.hoverHop) } }

    /// `away` is how fast the cursor moves away from the buddy, in points per second.
    mutating func step(distance d: CGFloat, limit: CGFloat, away raw: CGFloat, dt: CGFloat, hovered: Bool = false) {
        let goal = Spring.goal(distance: d, limit: limit, hovered: hovered)
        away += (max(-4000, min(4000, raw)) - away) * (1 - exp(-dt / Tuning.velocitySmoothing))
        // Nothing inside the calm zone, then fading in, so crossing its edge does not jerk.
        let grip = max(0, min(1, (d - Tuning.calmZone) / Tuning.calmZone))
        let kick = -Tuning.velocityKick * away * grip
        var left = dt
        while left > 0 {
            let h = min(left, 1.0 / 240)
            velocity += (Tuning.stiffness * (goal - scale) - Tuning.damping * velocity + kick) * h
            scale += velocity * h
            left -= h
        }
        scale = max(0.15, min(1.3, scale))
    }

    func settled(at goal: CGFloat) -> Bool { abs(goal - scale) < 0.002 && abs(velocity) < 0.01 }
}

func distance(from p: CGPoint, to r: CGRect) -> CGFloat {
    hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
}

/// Top left of the cursor; flips to the other side where there is no room. Screen coordinates, y up.
func place(body: CGSize, cursor: CGPoint, screen: CGRect) -> CGRect {
    let gap = Tuning.cursorGap
    var x = cursor.x - gap - body.width
    var y = cursor.y + gap
    if x < screen.minX { x = cursor.x + gap * 2 }
    if y + body.height > screen.maxY { y = cursor.y - gap * 2 - body.height }
    x = max(screen.minX, min(x, screen.maxX - body.width))
    y = max(screen.minY, min(y, screen.maxY - body.height))
    return CGRect(origin: CGPoint(x: x, y: y), size: body)
}

// MARK: - Art

/// Where the character sits on the 160 x 160 canvas once it has settled (y down).
let bodyOnCanvas: [String: CGRect] = [
    "question": CGRect(x: 43, y: 3, width: 74, height: 130),
    "done": CGRect(x: 12, y: 25, width: 137, height: 132),
]

/// Frames are opened when needed and unpacked ahead of time in the background, so the buddy
/// appears at once and a new one starting never holds anything up.
final class Clip {
    private let paths: [String]
    private var images: [CGImage?]
    private let lock = NSLock()
    var count: Int { paths.count }

    init(_ dir: String) {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
        paths = names.map { dir + "/" + $0 }
        images = Array(repeating: nil, count: names.count)
    }

    subscript(i: Int) -> CGImage? {
        lock.lock(); let ready = images[i]; lock.unlock()
        if let ready { return ready }
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: paths[i]) as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        lock.lock(); images[i] = img; lock.unlock()
        return img
    }
}

/// Pixel-art smoke in the colours of the pack, drawn on an 80 x 80 grid.
func poofFrames() -> [CGImage] {
    let n = 80, count = 9
    let puffs: [(angle: Double, reach: Double, size: Double)] = [
        (0.1, 25, 9), (0.9, 23, 10), (1.7, 26, 8), (2.5, 24, 10), (3.3, 26, 9), (4.1, 23, 8), (4.9, 25, 10), (5.6, 24, 8),
        (0.5, 11, 11), (2.6, 11, 11), (4.7, 11, 11),
    ]
    return (0..<count).compactMap { f in
        let t = Double(f + 1) / Double(count)
        let spread = 1 - pow(1 - t, 2.4)
        let size = t < 0.3 ? 0.75 + t : 1.05 * (1 - (t - 0.3) / 0.75)
        var inside = [Bool](repeating: false, count: n * n), light = inside
        for y in 0..<n { for x in 0..<n {
            for p in puffs {
                let dx = Double(x) + 0.5 - 40 - cos(p.angle) * p.reach * (0.35 + spread)
                let dy = Double(y) + 0.5 - 40 - sin(p.angle) * p.reach * (0.35 + spread)
                let r = p.size * size
                if dx * dx + dy * dy < r * r { inside[y * n + x] = true }
                let lx = dx + r * 0.2, ly = dy + r * 0.25
                if lx * lx + ly * ly < r * r * 0.55 { light[y * n + x] = true }
            }
        } }
        var px = [UInt8](repeating: 0, count: n * n * 4)
        func paint(_ i: Int, _ c: (UInt8, UInt8, UInt8)) { px[i * 4] = c.0; px[i * 4 + 1] = c.1; px[i * 4 + 2] = c.2; px[i * 4 + 3] = 255 }
        for y in 0..<n { for x in 0..<n {
            let i = y * n + x
            if inside[i] {
                paint(i, light[i] ? (247, 241, 230) : (226, 205, 190))
            } else if (x > 0 && inside[i - 1]) || (x < n - 1 && inside[i + 1]) || (y > 0 && inside[i - n]) || (y < n - 1 && inside[i + n]) {
                paint(i, (43, 33, 64))
            }
        } }
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return ctx?.makeImage()
    }
}

// MARK: - Window

/// Holds a lock for as long as this process lives. False if another buddy has it.
func onlyBuddy(_ path: String?) -> Bool {
    let fd = open(path ?? NSTemporaryDirectory() + "claude-buddy.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    return fd < 0 || flock(fd, LOCK_EX | LOCK_NB) == 0
}

/// The pointing hand. macOS only lets the app in front change the cursor, and coming to the front would
/// take the keyboard away from you, so this asks the window server for permission. That call is not public;
/// if it ever disappears, the cursor simply stays an arrow.
final class Hand {
    private var shown = false
    private lazy var allowed: Bool = {
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let everywhere = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
        guard let a = dlsym(everywhere, "_CGSDefaultConnection"), let b = dlsym(everywhere, "CGSSetConnectionProperty") else { return false }
        let me = unsafeBitCast(a, to: Connection.self)()
        return unsafeBitCast(b, to: SetProperty.self)(me, me, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()

    /// Called on every update: the app underneath may set its own cursor in between.
    func show(_ on: Bool) {
        if on {
            if allowed { NSCursor.pointingHand.set(); shown = true }
        } else if shown {
            shown = false
            // Leave it alone if the app underneath has already chosen another one.
            if let c = NSCursor.currentSystem, c.hotSpot != NSCursor.pointingHand.hotSpot { return }
            NSCursor.arrow.set()
        }
    }
}

final class BuddyView: NSView {
    var onLeft: () -> Void = {}
    var onRight: () -> Void = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { event.modifierFlags.contains(.control) ? onRight() : onLeft() }
    override func rightMouseDown(with event: NSEvent) { onRight() }
}

final class Buddy: NSObject, NSApplicationDelegate {
    let kind: String, assets: String, url: String?, app: String?
    let cursorFile = ProcessInfo.processInfo.environment["CLAUDE_BUDDY_CURSOR_FILE"]  // tests: "x y"
    let dumpDir = ProcessInfo.processInfo.environment["CLAUDE_BUDDY_DUMP_DIR"]        // tests: rendered frames

    var panel: NSPanel!
    let art = CALayer()
    var entrance = Clip(""), loop = Clip(""), poof: [CGImage] = []
    var rest = CGRect.zero          // the character on screen at full size
    var limit: CGFloat = 500
    var spring = Spring()
    var born = 0.0, last = 0.0, lastMove = 0.0, poofAt: Double?
    var lastDistance: CGFloat = 0, lastCursor = CGPoint.zero
    var hovered = false, clock = 0.0, pace = 1.0  // seconds of animation played, and how fast it plays
    let hand = Hand()
    var timer: Timer?, link: AnyObject?, fast: Bool?, dumped = 0
    var trace: FileHandle?
    let environment = ProcessInfo.processInfo.environment

    init(kind: String, assets: String, url: String?, app: String?) {
        self.kind = kind; self.assets = assets; self.url = url; self.app = app
    }

    var now: Double { ProcessInfo.processInfo.systemUptime }

    func cursor() -> CGPoint {
        if let f = cursorFile, let s = try? String(contentsOfFile: f, encoding: .utf8) {
            let v = s.split(whereSeparator: { $0 == " " || $0 == "\n" }).compactMap { Double($0) }
            if v.count == 2 { lastCursorRead = CGPoint(x: v[0], y: v[1]) }
            return lastCursorRead
        }
        return NSEvent.mouseLocation
    }
    var lastCursorRead = CGPoint.zero

    func applicationDidFinishLaunching(_ n: Notification) {
        guard onlyBuddy(environment["CLAUDE_BUDDY_LOCK"]) else { print("busy"); exit(0) }
        entrance = Clip("\(assets)/\(kind)-entrance")
        loop = Clip("\(assets)/\(kind)-loop")
        guard bodyOnCanvas[kind] != nil, loop.count > 0 else {
            FileHandle.standardError.write("claude-buddy: no art for \(kind) in \(assets)\n".data(using: .utf8)!)
            exit(3)
        }
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = BuddyView(frame: .zero)
        view.wantsLayer = true
        view.onLeft = { [weak self] in self?.click() }
        view.onRight = { [weak self] in self?.leave("dismissed") }
        art.bounds = CGRect(x: 0, y: 0, width: Tuning.canvas, height: Tuning.canvas)
        art.minificationFilter = .trilinear
        view.layer!.addSublayer(art)
        panel.contentView = view
        if environment["CLAUDE_BUDDY_FAINT"] != nil { panel.alphaValue = 0.01 }  // tests

        guard settle() else { exit(3) }
        born = now; last = born; lastMove = born
        tick()
        panel.orderFrontRegardless()
        setFast(true)
        print("shown"); fflush(stdout)

        let entrance = self.entrance, loop = self.loop
        DispatchQueue.global(qos: .userInitiated).async {
            for i in 0..<entrance.count { _ = entrance[i] }
            for i in 0..<loop.count { _ = loop[i] }
            let smoke = poofFrames()
            DispatchQueue.main.async { self.poof = smoke }
        }
        // Wake up on the first movement instead of at the next slow update.
        let wake: (NSEvent) -> Void = { [weak self] _ in self?.setFast(true) }
        NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged], handler: wake)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.poofAt == nil else { return }
            // Its display was unplugged or resized: come to the cursor again.
            if !NSScreen.screens.contains(where: { $0.frame.contains(self.rest) }) { _ = self.settle() }
        }

        // claude-ping closes our stdin when you have seen or answered it, or if claude-ping itself is gone.
        DispatchQueue.global().async {
            while !FileHandle.standardInput.availableData.isEmpty {}
            DispatchQueue.main.async { self.leave("closed") }
        }
    }

    /// Take a place next to the cursor.
    func settle() -> Bool {
        let p = cursor(), body = bodyOnCanvas[kind]!, c = Tuning.canvas
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) ?? NSScreen.main else { return false }
        limit = screen.frame.width * Tuning.awayFraction
        rest = place(body: body.size, cursor: p, screen: screen.visibleFrame)
        // Whole points, so every pixel of the art lands exactly on screen pixels.
        rest.origin = CGPoint(x: rest.minX.rounded(), y: rest.minY.rounded())
        // The window is larger than the art, so the wobble and the poof are never cut off.
        let side = c * 1.6, margin = (side - c) / 2
        let frame = CGRect(x: rest.minX - body.minX - margin, y: rest.minY - (c - body.maxY) - margin, width: side, height: side)
        panel.setFrame(frame, display: false)
        // Scale around the middle of the character, not of the canvas.
        art.anchorPoint = CGPoint(x: body.midX / c, y: 1 - body.midY / c)
        art.position = CGPoint(x: rest.midX - frame.minX, y: rest.midY - frame.minY)
        lastCursor = p; lastDistance = distance(from: p, to: rest)
        return true
    }

    /// In step with the display while something moves, about 15 updates a second while it just sits there.
    func setFast(_ on: Bool) {
        if fast == on { return }
        fast = on
        if #available(macOS 14, *) {
            if link == nil {
                let l = panel.contentView!.displayLink(target: self, selector: #selector(tick))
                l.add(to: .main, forMode: .common)
                link = l
            }
            (link as! CADisplayLink).preferredFrameRateRange = on
                ? CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
                : CAFrameRateRange(minimum: 10, maximum: 20, preferred: 15)
        } else {
            timer?.invalidate()
            let t = Timer(timeInterval: on ? 1.0 / 60 : 1.0 / 15, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    @objc func tick() {
        let t = now, dt = CGFloat(min(0.1, max(0.001, t - last)))
        last = t
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); dump() }

        if let start = poofAt {
            let i = Int((t - start) / 0.055)
            if poof.isEmpty { poof = poofFrames() }
            if i >= poof.count { exit(0) }
            art.contents = poof[i]
            return
        }

        let p = cursor(), d = distance(from: p, to: rest)
        if d >= limit { return leave("away") }
        // Only the character itself takes clicks; everything around it stays usable.
        let s = spring.scale
        let hit = CGRect(x: rest.midX - rest.width * s / 2, y: rest.midY - rest.height * s / 2, width: rest.width * s, height: rest.height * s)
        let over = hit.contains(p) && t - born > 0.3
        panel?.ignoresMouseEvents = !over
        if over && !hovered { spring.hop() }
        hovered = over
        if cursorFile == nil { hand.show(over) }  // tests must not touch the real cursor

        spring.step(distance: d, limit: limit, away: (d - lastDistance) / dt, dt: dt, hovered: over)
        if p != lastCursor { lastMove = t }
        lastCursor = p; lastDistance = d
        art.transform = CATransform3DMakeScale(spring.scale, spring.scale, 1)
        // Crisp pixels at full size, even ones at sizes in between.
        art.magnificationFilter = abs(spring.scale - 1) < 0.004 ? .nearest : .linear
        writeTrace(d)

        // Its own clock, so speeding up and calming down never skips a frame.
        pace += ((over ? Tuning.hoverSpeed : 1) - pace) * (1 - exp(-Double(dt) / 0.12))
        clock += Double(dt) * pace
        let entranceTime = Double(entrance.count) / 24
        if clock < entranceTime {
            if let f = entrance[min(entrance.count - 1, Int(clock * 24))] { art.contents = f }
        } else {
            if let f = loop[Int((clock - entranceTime) * 12.5) % loop.count] { art.contents = f }
        }
        let still = !over && t - lastMove > 1 && spring.settled(at: Spring.target(distance: d, limit: limit))
        if fast != nil { setFast(!still || clock < entranceTime) }
    }

    func click() {
        if poofAt != nil { return }
        if let u = url.flatMap({ URL(string: $0) }) {
            NSWorkspace.shared.open(u)
        } else if let id = app, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration())
        }
        leave("clicked")
    }

    func leave(_ why: String) {
        if poofAt != nil { return }
        print(why); fflush(stdout)
        poofAt = now
        hand.show(false)
        panel?.ignoresMouseEvents = true
        let s = max(0.5, spring.scale)
        art.transform = CATransform3DMakeScale(s, s, 1)
        // The poof is drawn around the middle of its canvas, so centre that on the character.
        let at = art.position
        CATransaction.begin(); CATransaction.setDisableActions(true)
        art.anchorPoint = CGPoint(x: 0.5, y: 0.5); art.position = at
        if poof.isEmpty { poof = poofFrames() }
        art.contents = poof[0]
        CATransaction.commit()
        setFast(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { exit(0) }  // the display may be asleep
    }

    func writeTrace(_ d: CGFloat) {
        guard let path = environment["CLAUDE_BUDDY_TRACE"] else { return }
        if trace == nil {
            FileManager.default.createFile(atPath: path, contents: nil)
            trace = FileHandle(forWritingAtPath: path)
        }
        trace?.write(String(format: "%.5f %.2f %.5f %.4f\n", Date().timeIntervalSince1970, Double(d), Double(spring.scale), clock).data(using: .utf8)!)
    }

    func dump() {
        guard let dir = dumpDir, let view = panel?.contentView, let layer = view.layer else { return }
        dumped += 1
        if dumped % 3 != 0 { return }
        let w = Int(view.bounds.width)
        guard let ctx = CGContext(data: nil, width: w, height: w, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        layer.render(in: ctx)
        if let img = ctx.makeImage(), let out = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: String(format: "%@/%06d.png", dir, Int((now - born) * 1000))) as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(out, img, nil); CGImageDestinationFinalize(out)
        }
    }
}

// MARK: - Self test

func selftest() -> Never {
    var failed = 0
    func check(_ name: String, _ ok: Bool) { print((ok ? "PASS " : "FAIL ") + name); if !ok { failed += 1 } }
    let lim: CGFloat = 480
    check("full size inside 40 px", Spring.target(distance: 0, limit: lim) == 1 && Spring.target(distance: 40, limit: lim) == 1)
    check("smaller when further", Spring.target(distance: 150, limit: lim) > Spring.target(distance: 300, limit: lim))
    check("smallest at the limit", abs(Spring.target(distance: lim, limit: lim) - Tuning.smallest) < 0.001)
    var calm = Spring()
    for i in 0..<120 { calm.step(distance: CGFloat(i % 40), limit: lim, away: 3000, dt: 1.0 / 60) }
    check("no movement at all inside 40 px", calm.scale == 1 && calm.velocity == 0)
    func overshoot(_ seconds: CGFloat) -> CGFloat {  // cursor goes from 40 to 300 px in this time, then stops
        var s = Spring(), low: CGFloat = 1, t: CGFloat = 0
        while t < seconds + 3 {
            let d = min(300, 40 + 260 * t / seconds)
            s.step(distance: d, limit: lim, away: t < seconds ? 260 / seconds : 0, dt: 1.0 / 60)
            low = min(low, s.scale); t += 1.0 / 60
        }
        check(String(format: "settles after a %.2f s move", Double(seconds)), abs(s.scale - Spring.target(distance: 300, limit: lim)) < 0.005)
        return Spring.target(distance: 300, limit: lim) - low
    }
    // A real mouse reports in uneven bursts; a steady move away must still shrink steadily.
    var noisy = Spring(), wrong = 0, before: CGFloat = 1, prev: CGFloat = 0
    for i in 0..<60 {
        let d = CGFloat(i % 2 == 0 ? i : i - 1) * 6
        noisy.step(distance: d, limit: lim, away: (d - prev) * 60, dt: 1.0 / 60)
        if noisy.scale > before + 0.0001 { wrong += 1 }
        before = noisy.scale; prev = d
    }
    check("jittery mouse, steady zoom", wrong == 0)
    // Every distance settles on its own size, whatever the display's refresh rate.
    var worst: CGFloat = 0
    for hz: CGFloat in [15, 60, 120] {
        for d: CGFloat in stride(from: 0, through: lim, by: 20) {
            var s = Spring()
            for i in 0..<Int(hz * 4) { s.step(distance: d, limit: lim, away: i == 0 ? d * hz : 0, dt: 1 / hz) }
            worst = max(worst, abs(s.scale - Spring.target(distance: d, limit: lim)))
        }
    }
    check(String(format: "every distance settles at its size (worst error %.4f)", Double(worst)), worst < 0.003)
    // In and out over and over at changing speeds: never out of bounds, always back to full size.
    var play = Spring(), low: CGFloat = 1, high: CGFloat = 1
    for round in 1...200 {
        let frames = 4 + round * 7 % 60, far = CGFloat(60 + round * 37 % 400)
        for leg in 0..<2 { for f in 1...frames {
            let x = far * CGFloat(f) / CGFloat(frames), d = leg == 0 ? x : far - x
            play.step(distance: d, limit: lim, away: (leg == 0 ? 1 : -1) * far / CGFloat(frames) * 60, dt: 1.0 / 60)
            low = min(low, play.scale); high = max(high, play.scale)
        } }
    }
    for _ in 0..<240 { play.step(distance: 0, limit: lim, away: 0, dt: 1.0 / 60) }
    check(String(format: "200 trips stay in bounds (%.2f to %.2f) and end at full size", Double(low), Double(high)),
          low > 0.15 && high < 1.3 && abs(play.scale - 1) < 0.001)
    // Hovering: hops past its hover size, stays a bit bigger, comes back; restless edges cannot pump it up.
    var h = Spring(), top: CGFloat = 1
    h.hop(); for _ in 0..<240 { h.step(distance: 0, limit: lim, away: 0, dt: 1.0 / 60, hovered: true); top = max(top, h.scale) }
    check(String(format: "hover hops to %.2f, rests at %.2f", Double(top), Double(h.scale)), top > Tuning.hoverScale + 0.04 && top < 1.28 && h.settled(at: Tuning.hoverScale))
    for _ in 0..<240 { h.step(distance: 0, limit: lim, away: 0, dt: 1.0 / 60) }
    check("back to full size after hovering", h.settled(at: 1))
    top = 1; for i in 0..<2000 { let on = (i / 3) % 2 == 0; if on && i % 6 == 0 { h.hop() }; h.step(distance: 0, limit: lim, away: 0, dt: 1.0 / 60, hovered: on); top = max(top, h.scale) }
    check(String(format: "hovering on and off quickly stays in bounds (%.2f)", Double(top)), top < 1.28)
    let quick = overshoot(0.12), slow = overshoot(1.5)
    check(String(format: "faster move bounces more (%.3f > %.3f)", Double(quick), Double(slow)), quick > slow + 0.03)
    let scr = CGRect(x: 0, y: 0, width: 1440, height: 900), b = CGSize(width: 137, height: 132)
    let mid = place(body: b, cursor: CGPoint(x: 700, y: 400), screen: scr)
    check("top left of the cursor", mid.maxX < 700 && mid.minY > 400)
    for p in [CGPoint(x: 2, y: 898), CGPoint(x: 1438, y: 898), CGPoint(x: 2, y: 2), CGPoint(x: 1438, y: 2)] {
        let r = place(body: b, cursor: p, screen: scr)
        check("corner \(Int(p.x)),\(Int(p.y)): visible, not under the cursor", scr.contains(r) && !r.contains(p) && distance(from: p, to: r) <= 40)
    }
    print(failed == 0 ? "all passed" : "\(failed) FAILED")
    exit(failed == 0 ? 0 : 1)
}

// MARK: - Start

let args = CommandLine.arguments
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count, !args[i + 1].isEmpty else { return nil }
    return args[i + 1]
}
if args.contains("--selftest") { selftest() }
guard let kind = option("--kind"), let assets = option("--assets") else {
    print("usage: claude-buddy --kind question|done --assets <dir> [--url <link>] [--app <bundle id>]")
    exit(2)
}
let app = NSApplication.shared
let buddy = Buddy(kind: kind, assets: assets, url: option("--url"), app: option("--app"))
app.setActivationPolicy(.accessory)
app.delegate = buddy
app.run()
