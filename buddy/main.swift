// claude-buddy: a small creature that pops up next to the cursor and stays until you react.
//
//   claude-buddy --kind question|done --assets <dir> [--url <link>] [--app <bundle id>]
//
// Prints one word when it goes: clicked, dismissed (right-click), away (cursor left) or closed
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
    static let cursorGap: CGFloat = 10
}

struct Spring {
    var scale: CGFloat = 1
    var velocity: CGFloat = 0

    static func target(distance d: CGFloat, limit: CGFloat) -> CGFloat {
        if d <= Tuning.calmZone { return 1 }
        let t = min(1, (d - Tuning.calmZone) / max(1, limit - Tuning.calmZone))
        return 1 - (1 - Tuning.smallest) * t
    }

    /// `away` is how fast the cursor moves away from the buddy, in points per second.
    mutating func step(distance d: CGFloat, limit: CGFloat, away: CGFloat, dt: CGFloat) {
        let goal = Spring.target(distance: d, limit: limit)
        let kick = d > Tuning.calmZone ? -Tuning.velocityKick * max(-4000, min(4000, away)) : 0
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

func loadFrames(_ dir: String) -> [CGImage] {
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
    return names.compactMap { name in
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: dir + "/" + name) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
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
    var entrance: [CGImage] = [], loop: [CGImage] = [], poof: [CGImage] = []
    var rest = CGRect.zero          // the character on screen at full size
    var limit: CGFloat = 500
    var spring = Spring()
    var born = 0.0, last = 0.0, lastMove = 0.0, poofAt: Double?
    var lastDistance: CGFloat = 0, lastCursor = CGPoint.zero
    var timer: Timer?, fast = false, dumped = 0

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
        entrance = loadFrames("\(assets)/\(kind)-entrance")
        loop = loadFrames("\(assets)/\(kind)-loop")
        poof = poofFrames()
        guard let body = bodyOnCanvas[kind], !loop.isEmpty else {
            FileHandle.standardError.write("claude-buddy: no art for \(kind) in \(assets)\n".data(using: .utf8)!)
            exit(3)
        }
        let p = cursor()
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) ?? NSScreen.main else { exit(3) }
        limit = screen.frame.width * Tuning.awayFraction
        rest = place(body: body.size, cursor: p, screen: screen.visibleFrame)

        // The window is larger than the art, so the wobble and the poof are never cut off.
        let side = Tuning.canvas * 1.6, c = Tuning.canvas
        let canvasOrigin = CGPoint(x: rest.minX - body.minX, y: rest.minY - (c - body.maxY))
        let frame = CGRect(x: canvasOrigin.x - (side - c) / 2, y: canvasOrigin.y - (side - c) / 2, width: side, height: side)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = BuddyView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        view.onLeft = { [weak self] in self?.click() }
        view.onRight = { [weak self] in self?.leave("dismissed") }
        // Scale around the middle of the character, not of the canvas.
        art.anchorPoint = CGPoint(x: body.midX / c, y: 1 - body.midY / c)
        art.bounds = CGRect(x: 0, y: 0, width: c, height: c)
        art.position = CGPoint(x: rest.midX - frame.minX, y: rest.midY - frame.minY)
        art.magnificationFilter = .nearest
        art.minificationFilter = .linear
        view.layer!.addSublayer(art)
        panel.contentView = view

        born = now; last = born; lastMove = born
        lastCursor = p; lastDistance = distance(from: p, to: rest)
        tick()
        panel.orderFrontRegardless()
        setFast(true)

        // claude-ping closes our stdin when you have seen or answered it, or if claude-ping itself is gone.
        DispatchQueue.global().async {
            while !FileHandle.standardInput.availableData.isEmpty {}
            DispatchQueue.main.async { self.leave("closed") }
        }
    }

    /// 60 updates a second while something moves, 15 while it just sits there.
    func setFast(_ on: Bool) {
        if timer != nil && fast == on { return }
        fast = on
        timer?.invalidate()
        let t = Timer(timeInterval: on ? 1.0 / 60 : 1.0 / 15, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func tick() {
        let t = now, dt = CGFloat(min(0.1, max(0.001, t - last)))
        last = t
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); dump() }

        if let start = poofAt {
            let i = Int((t - start) / 0.055)
            if i >= poof.count { exit(0) }
            art.contents = poof[i]
            return
        }

        let p = cursor(), d = distance(from: p, to: rest)
        if d >= limit { return leave("away") }
        spring.step(distance: d, limit: limit, away: (d - lastDistance) / dt, dt: dt)
        if p != lastCursor { lastMove = t }
        lastCursor = p; lastDistance = d
        art.transform = CATransform3DMakeScale(spring.scale, spring.scale, 1)

        // Only the character itself takes clicks; everything around it stays usable.
        let s = spring.scale
        let hit = CGRect(x: rest.midX - rest.width * s / 2, y: rest.midY - rest.height * s / 2, width: rest.width * s, height: rest.height * s)
        panel?.ignoresMouseEvents = !(hit.contains(p) && t - born > 0.3)

        let age = t - born, entranceTime = Double(entrance.count) / 24
        if age < entranceTime {
            art.contents = entrance[min(entrance.count - 1, Int(age * 24))]
        } else {
            art.contents = loop[Int((age - entranceTime) * 12.5) % loop.count]
        }
        if panel != nil {
            let still = t - lastMove > 1 && spring.settled(at: Spring.target(distance: d, limit: limit))
            setFast(!still || age < entranceTime)
        }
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
        panel?.ignoresMouseEvents = true
        let s = max(0.5, spring.scale)
        art.transform = CATransform3DMakeScale(s, s, 1)
        // The poof is drawn around the middle of its canvas, so centre that on the character.
        let at = art.position
        CATransaction.begin(); CATransaction.setDisableActions(true)
        art.anchorPoint = CGPoint(x: 0.5, y: 0.5); art.position = at
        art.contents = poof[0]
        CATransaction.commit()
        setFast(true)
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
