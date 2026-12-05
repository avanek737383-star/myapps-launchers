import AppKit
import ApplicationServices
import CoreGraphics

// Launcher — a one-shot picker for the .command launchers and .app items
// (bundles or symlinks to bundles) in ~/Applications/<CFBundleName>.
//
// FOLDER SHORTCUTS VARIANT (Dec 3, 2026): this copy of the shared source
// builds ONLY the Folder Shortcuts launcher. Its scan additionally accepts
// Finder alias files whose target is a folder (the content folder holds
// folder shortcuts, not apps); opening an alias with NSWorkspace resolves
// it and opens the target folder in Finder. The shared main.swift used by
// the other nine launchers is untouched.
// One shared source builds every category app (MyApps, Bluestacks, ...):
// the folder it scans is derived from the app's own CFBundleName, so each
// bundle shows the contents of its same-named folder in ~/Applications.
// Click a launcher to run it (in Terminal, via NSWorkspace), Esc or focus loss dismisses.
// The panel pops up from just above the Dock (stack-style, with a tail) and grows upward.
// The tail points at the app's Dock icon: its center is measured fresh at
// every launch from the Dock's own Accessibility tree (see
// dockTileAnchorViaAX), so it is identical on every launch and follows
// the icon when the Dock is rearranged. If the AX read is unavailable
// (the app is not Accessibility-trusted), a model computed from
// com.apple.dock.plist + the Dock window's frame (see dockTileAnchor)
// is used instead, with the cursor as the last resort. The panel is laid
// out on the screen that contains the anchor point — never NSScreen.main,
// which follows the key window and so names the wrong display whenever a
// window on a second screen was focused last (Dec 3, 2026 fix).

let appName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
    ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
    ?? "MyApps"
let launchersDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Applications/MyApps Folders/\(appName)")

// Shared animation timing for every launcher built from this source
// (slowed down at Andrew's request, Dec 3, 2026 — the original 0.2/0.15
// felt too fast).
let openDuration: TimeInterval = 0.4
let closeDuration: TimeInterval = 0.3

// Height of the primary display (the one whose frame origin is (0,0)).
// Quartz and Accessibility positions are measured from the TOP-left of
// this display while AppKit measures from the BOTTOM-left, so a y in
// either of those systems converts to AppKit as primaryHeight - y.
func primaryScreenHeight() -> CGFloat {
    for s in NSScreen.screens where s.frame.origin == .zero {
        return s.frame.height
    }
    return NSScreen.screens.first?.frame.height ?? 0
}

// The screen whose frame contains a global AppKit point. The flyout is
// laid out on the screen containing its Dock-tile anchor — NOT on
// NSScreen.main, which is simply whichever screen holds the key window:
// with a window focused on a second display, NSScreen.main named that
// display and the panel was clamped into its lower-right corner
// (Andrew's two-screen bug, Dec 3, 2026).
func screenContaining(_ point: NSPoint) -> NSScreen? {
    return NSScreen.screens.first { $0.frame.contains(point) }
}

// PRIMARY anchor source: this app's Dock tile center, measured live
// from the Dock process's Accessibility tree at launch. This is ground
// truth — the position where the Dock actually drew the icon — so it
// cannot drift the way the computed model below can (that model cannot
// count minimized-window tiles, and its running-app count is a sample,
// not a measurement). Returns nil when the app is not Accessibility-
// trusted (AXIsProcessTrusted() == false) or when no tile matches this
// bundle; the caller then falls back to the model. AX positions share
// AppKit's x axis; the y is converted from AX's top-left origin (see
// primaryScreenHeight).
func dockTileAnchorViaAX() -> NSPoint? {
    guard AXIsProcessTrusted() else { return nil }
    guard let dock = NSWorkspace.shared.runningApplications.first(
        where: { $0.bundleIdentifier == "com.apple.dock" }) else { return nil }
    let root = AXUIElementCreateApplication(dock.processIdentifier)
    let myPath = Bundle.main.bundleURL.path

    func children(of el: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            el, kAXChildrenAttribute as CFString, &ref) == .success,
              let arr = ref as? [AXUIElement] else { return [] }
        return arr
    }
    func point(of el: AXUIElement, _ attr: String) -> CGPoint? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success,
              let v = ref, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(v as! AXValue, .cgPoint, &p) ? p : nil
    }
    func size(of el: AXUIElement, _ attr: String) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success,
              let v = ref, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var s = CGSize.zero
        return AXValueGetValue(v as! AXValue, .cgSize, &s) ? s : nil
    }

    // Depth-limited walk of the Dock's tree looking for the tile whose
    // URL is this app's bundle.
    var stack: [(AXUIElement, Int)] = [(root, 0)]
    while let (el, depth) = stack.popLast() {
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            el, kAXURLAttribute as CFString, &ref) == .success,
           let url = ref as? URL, url.path == myPath,
           let pos = point(of: el, kAXPositionAttribute),
           let sz = size(of: el, kAXSizeAttribute) {
            // Tile center x is shared with AppKit and is exact. For y,
            // the Dock flip-flops between two reporting conventions --
            // measured live on Dec 3, 2026, the same tile reported
            // pos.y = 831.3 in one sample and 905.0 a minute later with
            // the Dock's layout unchanged: in one convention pos.y is
            // the tile's TOP edge in CG coordinates, in the other its
            // BOTTOM edge. The two candidate centers differ by a full
            // tile height (~64pt); exactly one of them lands inside a
            // screen's Dock band (the strip along the bottom edge that
            // the screen's visibleFrame excludes), so validate and
            // return that one. (The anchor's y only selects the layout
            // screen -- the panel's y comes from visibleFrame -- but
            // the wrong candidate sits below the screen entirely, which
            // silently defeated screenContaining and the screen-
            // selection fix that relied on it.)
            let cx = pos.x + sz.width / 2
            let ph = primaryScreenHeight()
            let cyTop = ph - (pos.y + sz.height / 2)
            let cyBottom = ph - (pos.y - sz.height / 2)
            for cy in [cyTop, cyBottom] {
                let p = NSPoint(x: cx, y: cy)
                if let s = screenContaining(p), p.y <= s.visibleFrame.minY + 6 {
                    return p
                }
            }
            return NSPoint(x: cx, y: cyTop)
        }
        if depth < 5 {
            for c in children(of: el) { stack.append((c, depth + 1)) }
        }
    }
    return nil
}

// FALLBACK anchor source (used when the AX measurement above is
// unavailable): deterministic Dock tile center for THIS app, computed fresh at every
// launch so the popover tail points at the app's Dock icon wherever it
// currently sits — and lands in exactly the same place every time,
// unlike the old cursor method (each click lands on a different part of
// the icon; Andrew measured ±70px of jitter).
//
// Inputs: com.apple.dock.plist (own index within persistent-apps,
// tilesize, magnification) + the Dock window's frame from CGWindowList
// + a live count of running-but-unpinned apps (they occupy tile slots
// too). Geometry, calibrated against the Dock's own accessibility
// positions on Andrew's Mac (tilesize 47, verified Dec 3, 2026): every
// tile slot is pitch = tilesize + 2 wide; the left section is Finder
// (1 slot) + persistent-apps + running unpinned apps; then a separator
// (0.45 × pitch); then persistent-others + minimized windows + Trash.
// The strip is centered within the Dock's window (a single full-screen
// window on this macOS). Minimized-window tiles cannot be counted —
// CGWindowList cannot tell a minimized window from one on another
// Space — so each minimized window biases the result by +pitch/2:
// bounded, deterministic, and exact under rearrangement.
// Returns nil (→ cursor fallback) when magnification is on, the plist
// is unreadable, or this app has no persistent-apps tile.
func dockTileAnchor() -> NSPoint? {
    let plistURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
    guard let data = try? Data(contentsOf: plistURL),
          let plist = try? PropertyListSerialization.propertyList(
              from: data, options: [], format: nil) as? [String: Any],
          let tilesize = (plist["tilesize"] as? NSNumber)?.doubleValue,
          (plist["magnification"] as? Bool) != true,
          let apps = plist["persistent-apps"] as? [[String: Any]]
    else { return nil }
    let others = plist["persistent-others"] as? [[String: Any]] ?? []

    // Own index within persistent-apps: match bundle id first, then path.
    let myID = Bundle.main.bundleIdentifier
    let myPath = Bundle.main.bundleURL.path
    var index: Int? = nil
    var pinnedIDs = Set<String>()
    for (i, tile) in apps.enumerated() {
        guard let td = tile["tile-data"] as? [String: Any] else { continue }
        if let bid = td["bundle-identifier"] as? String {
            pinnedIDs.insert(bid)
            if bid == myID { index = i }
        }
        if index == nil,
           let fd = td["file-data"] as? [String: Any],
           let s = fd["_CFURLString"] as? String,
           let u = URL(string: s) {
            let p = u.path.hasSuffix("/") ? String(u.path.dropLast()) : u.path
            if p == myPath { index = i }
        }
    }
    guard let idx = index else { return nil }
    for tile in others {
        if let td = tile["tile-data"] as? [String: Any],
           let bid = td["bundle-identifier"] as? String {
            pinnedIDs.insert(bid)
        }
    }

    // Running-but-unpinned regular apps occupy slots after the pinned ones.
    var running = 0
    for app in NSWorkspace.shared.runningApplications {
        guard app.activationPolicy == .regular,
              let bid = app.bundleIdentifier,
              bid != "com.apple.finder",
              !pinnedIDs.contains(bid) else { continue }
        running += 1
    }

    // The Dock process's window frame (widest Dock window wins). The
    // on-screen window list intermittently omits the Dock's window
    // (observed Dec 3, 2026); if no Dock window is in it, retry with
    // the full window list before giving up.
    var winList = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
    if winList?.contains(where: {
        ($0[kCGWindowOwnerName as String] as? String) == "Dock"
    }) != true {
        winList = CGWindowListCopyWindowInfo(
            [], kCGNullWindowID) as? [[String: Any]]
    }
    guard let list = winList else { return nil }
    var dockMinX: CGFloat? = nil
    var dockWidth: CGFloat = 0
    var dockMinYCg: CGFloat = 0
    var dockHeightCg: CGFloat = 0
    for w in list {
        guard (w[kCGWindowOwnerName as String] as? String) == "Dock",
              let b = w[kCGWindowBounds as String] as? [String: Any],
              let x = b["X"] as? Double,
              let y = b["Y"] as? Double,
              let wd = b["Width"] as? Double,
              let ht = b["Height"] as? Double else { continue }
        if CGFloat(wd) > dockWidth {
            dockWidth = CGFloat(wd)
            dockMinX = CGFloat(x)
            dockMinYCg = CGFloat(y)
            dockHeightCg = CGFloat(ht)
        }
    }
    guard let winMinX = dockMinX else { return nil }

    let pitch = CGFloat(tilesize) + 2
    let separator = 0.45 * pitch
    let slots = CGFloat(1 + apps.count + running + others.count + 1)
    let stripW = slots * pitch + separator
    let stripMinX = winMinX + (dockWidth - stripW) / 2
    // +1 slot: Finder sits before persistent-apps. (AppKit x == CG x.)
    let centerX = stripMinX + CGFloat(idx + 1) * pitch + pitch / 2
    // For y, the Dock window's own center: on this macOS that window
    // spans the Dock's whole screen, so its center is squarely on that
    // screen; where the window hugs the strip instead, its center is the
    // tile row's center. Either way the point sits on the Dock's screen,
    // which is what the caller needs to pick the right display. Convert
    // from CG's top-left origin to AppKit's bottom-left origin.
    let centerYCg = dockMinYCg + dockHeightCg / 2
    return NSPoint(x: centerX, y: primaryScreenHeight() - centerYCg)
}

// Display name for a scanned item: .command/.app items drop their
// extension; alias files keep their full file name (an alias like
// "mining et. al cmds" has dots that are part of the name, not an
// extension to strip).
func displayName(for url: URL) -> String {
    let ext = url.pathExtension.lowercased()
    if ext == "command" || ext == "app" {
        return url.deletingPathExtension().lastPathComponent
    }
    return url.lastPathComponent
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.dismiss()
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            (NSApp.delegate as? AppDelegate)?.dismiss()
        } else {
            super.keyDown(with: event)
        }
    }
}

// Content view that draws the popover shape itself: a rounded-rect body with a
// small downward-pointing tail at the bottom. Flipped coordinates: y grows
// downward, so the body occupies the top and the tail the bottom strip.
final class PopoverView: NSView {
    let tailHeight: CGFloat = 12
    private let cornerRadius: CGFloat = 14
    private let tailHalfWidth: CGFloat = 11
    // Center x of the tail in view coordinates. Set by the delegate so the
    // tail points at the Dock icon that launched the app, even when the
    // panel itself had to be shifted sideways to stay on screen.
    // nil = panel center (fallback).
    var tailCenterX: CGFloat? = nil

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds
        let bodyRect = NSRect(x: bounds.minX, y: bounds.minY,
                              width: bounds.width, height: bounds.height - tailHeight)
        let midX = tailCenterX ?? bounds.midX
        let tailBaseY = bounds.maxY - tailHeight
        let tailTipY = bounds.maxY - 1

        let path = NSBezierPath()
        path.append(NSBezierPath(roundedRect: bodyRect,
                                 xRadius: cornerRadius, yRadius: cornerRadius))
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: midX - tailHalfWidth, y: tailBaseY))
        tail.line(to: NSPoint(x: midX + tailHalfWidth, y: tailBaseY))
        tail.line(to: NSPoint(x: midX, y: tailTipY))
        tail.close()
        path.append(tail)

        NSColor.windowBackgroundColor.setFill()
        path.fill()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: Panel!
    var becameKeyOnce = false
    var isDismissing = false
    let collapsedHeight: CGFloat = 14 // tail (12) + a sliver of body

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMainMenu()

        let fm = FileManager.default
        var launchers: [URL] = []
        if let items = try? fm.contentsOfDirectory(
            at: launchersDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            launchers = items
                .filter { url in
                    let ext = url.pathExtension.lowercased()
                    if ext == "command" || ext == "app" { return true }
                    // A symlink whose own name lacks the extension but
                    // which resolves to an .app bundle still counts.
                    if url.resolvingSymlinksInPath()
                        .pathExtension.lowercased() == "app" { return true }
                    // Folder Shortcuts variant: a Finder alias file whose
                    // target is a folder also counts.
                    if (try? url.resourceValues(forKeys: [.isAliasFileKey]))?
                           .isAliasFile == true,
                       let target = try? URL(resolvingAliasFileAt: url,
                                              options: []),
                       (try? target.resourceValues(forKeys: [.isDirectoryKey]))?
                           .isDirectory == true {
                        return true
                    }
                    return false
                }
                .sorted {
                    // One mixed list, ordered by display name regardless
                    // of item type.
                    displayName(for: $0)
                        .localizedCaseInsensitiveCompare(displayName(for: $1))
                        == .orderedAscending
                }
        }

        // Layout metrics. Round 2 (Dec 3, 2026): outer padding halved and
        // the footer dropped entirely — it only held the 'Open in Finder'
        // button, which Andrew asked to remove.
        let maxCols = 4
        let cellW: CGFloat = 104
        let cellH: CGFloat = 116
        let spacing: CGFloat = 0 // cells sit adjacent; the breathing room lives inside each cell
        let pad: CGFloat = 8
        let tailH: CGFloat = 12
        let count = max(launchers.count, 1)
        // Near-square grid (Dec 3, 2026, Andrew's spec): columns =
        // ceil(sqrt(itemCount)), so the grid stays as even-numbered
        // as possible -- 4 items -> 2x2, 6 -> 3 cols x 2 rows, 5 ->
        // 3 cols (3 + 2), 3 -> 2 cols (2 + 1), 11 -> 4 cols
        // (4 + 4 + 3). The partial last row stays centered. The
        // empty-folder state keeps the old full width so its label
        // fits. Height logic is unchanged; the anchor code below
        // centers whatever width results on the Dock icon, so the
        // tail still lands on the same target center.
        let cols = launchers.isEmpty ? maxCols : Int(ceil(sqrt(Double(launchers.count))))
        let rows = Int(ceil(Double(count) / Double(cols)))
        let width = CGFloat(cols) * cellW + CGFloat(cols - 1) * spacing + pad * 2
        let bodyHeight = pad * 2 + CGFloat(rows) * cellH
        let height = bodyHeight + tailH

        let content = PopoverView(frame: NSRect(x: 0, y: 0, width: width, height: height))

        if launchers.isEmpty {
            let label = NSTextField(labelWithString: "No launchers found in ~/Applications/\(appName)")
            label.frame = NSRect(x: pad, y: pad + 8, width: width - pad * 2, height: 20)
            label.alignment = .center
            content.addSubview(label)
        }

        for (i, url) in launchers.enumerated() {
            let col = i % cols
            let row = i / cols
            // Center each row horizontally within the panel: a short row
            // (e.g. 2 items in the 4-column grid) is offset by half of its
            // empty space instead of hugging the left edge.
            let itemsInRow = min(cols, launchers.count - row * cols)
            let rowOffset = CGFloat(cols - itemsInRow) * cellW / 2
            let x = pad + rowOffset + CGFloat(col) * cellW + CGFloat(col) * spacing
            let y = pad + CGFloat(row) * cellH

            let name = displayName(for: url)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 64, height: 64)

            let button = NSButton(frame: NSRect(x: x + (cellW - 72) / 2, y: y, width: 72, height: 72))
            button.image = icon
            button.imagePosition = .imageOnly
            button.isBordered = false
            button.bezelStyle = .shadowlessSquare
            button.target = self
            button.action = #selector(launcherClicked(_:))
            button.toolTip = name
            // Stash the path in the button's identifier
            button.identifier = NSUserInterfaceItemIdentifier(url.path)
            content.addSubview(button)

            let label = NSTextField(labelWithString: name)
            label.frame = NSRect(x: x + 2, y: y + 74, width: cellW - 4, height: 30)
            label.alignment = .center
            label.font = NSFont.systemFont(ofSize: 11)
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 2
            content.addSubview(label)
        }

        panel = Panel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.contentView = content
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        // NSPanel hides itself the moment the app deactivates, which made
        // the click-away close vanish instantly (the dismiss animation ran
        // on an already-hidden panel). Keep the panel on screen when the
        // app resigns active so the roll-up animation is actually seen;
        // dismiss() then terminates the app when the animation completes.
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.delegate = self
        panel.title = appName

        // Anchor just above the Dock, tail pointing at the app's Dock icon.
        // visibleFrame's minY already sits on top of the Dock, so the panel
        // (tail included) rests a few points above it. Horizontally the
        // icon's center is MEASURED from the Dock's Accessibility tree
        // (see dockTileAnchorViaAX) — the tile's true position, identical
        // on every launch and correct after a rearrangement. If AX is
        // unavailable, fall back to the computed model (see
        // dockTileAnchor), with a sanity guard: if Andrew just clicked a
        // Dock tile (cursor still in the Dock band) and the computed
        // center is far from the click, the plist read was stale — trust
        // the click. Last resort: the cursor, then screen center.
        // The layout screen is the one containing the anchor point (or,
        // failing that, the cursor) — never NSScreen.main, which follows
        // the key window and named the wrong display whenever a window on
        // a second screen was focused last (Dec 3, 2026).
        var finalFrame = NSRect(x: 0, y: 0, width: width, height: height)
        let mouse = NSEvent.mouseLocation
        var anchor: NSPoint? = nil
        if let measured = dockTileAnchorViaAX() {
            anchor = measured
        } else if let computed = dockTileAnchor() {
            if let dockScreen = screenContaining(computed),
               dockScreen.frame.contains(mouse),
               mouse.y - dockScreen.frame.minY < 80,
               abs(computed.x - mouse.x) > 60 {
                anchor = mouse
            } else {
                anchor = computed
            }
        }
        let targetScreen = anchor.flatMap { screenContaining($0) }
            ?? screenContaining(mouse)
            ?? NSScreen.main
        if let screen = targetScreen {
            let vf = screen.visibleFrame
            let iconX = anchor?.x
                ?? (screen.frame.contains(mouse) ? mouse.x : vf.midX)
            // Center the panel on the icon, clamped fully on screen.
            let panelX = min(max(iconX - width / 2, vf.minX + 8),
                             vf.maxX - width - 8)
            finalFrame.origin = NSPoint(x: panelX, y: vf.minY + 6)
            // If clamping shifted the panel, shift the tail instead so it
            // still points at the icon (kept clear of the rounded corners).
            content.tailCenterX = min(max(iconX - panelX, 24), width - 24)
        }
        // Start collapsed to just the tail, bottom edge pinned at the final y,
        // then grow upward into the full frame with a fade-in.
        let startFrame = NSRect(x: finalFrame.minX, y: finalFrame.minY,
                                width: width, height: collapsedHeight)
        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = openDuration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(finalFrame, display: true)
            panel.animator().alphaValue = 1
        }, completionHandler: nil)
    }

    private func buildMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(
            title: "Quit \(appName)",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    // Reverse of the open animation (shrink toward the bottom anchor + fade),
    // then terminate. This runs on EVERY close path — Esc, click-away/focus
    // loss, after launching an item — and termination happens
    // ONLY in the animation's final step, never before it.
    //
    // The animation is driven by a run-loop timer that sets frame/alpha
    // directly, NOT by the window animator proxy + NSAnimationContext
    // completion handler: on the click-away path the app has just resigned
    // active, and animator-proxy animations of a backgrounded app can be
    // cut short, making the panel vanish instantly instead of rolling up.
    // A .common-mode timer keeps firing while the app is inactive, and the
    // activity token keeps App Nap from throttling it for its short life.
    func dismiss() {
        guard !isDismissing else { return }
        isDismissing = true
        guard let panel = panel else {
            NSApp.terminate(nil)
            return
        }
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated], reason: "\(appName) close animation")
        let startFrame = panel.frame
        let startAlpha = panel.alphaValue
        let duration: TimeInterval = closeDuration
        let start = Date()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self = self, let panel = self.panel else {
                t.invalidate()
                return
            }
            let elapsed = Date().timeIntervalSince(start)
            let p = CGFloat(min(elapsed / duration, 1.0))
            let eased = p * p // ease-in
            let h = startFrame.height + (self.collapsedHeight - startFrame.height) * eased
            panel.setFrame(NSRect(x: startFrame.minX, y: startFrame.minY,
                                  width: startFrame.width, height: h),
                           display: true)
            panel.alphaValue = startAlpha * (1 - eased)
            if p >= 1.0 {
                t.invalidate()
                ProcessInfo.processInfo.endActivity(activity)
                NSApp.terminate(nil)
            }
        }
        timer.tolerance = 0
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func launcherClicked(_ sender: NSButton) {
        guard let path = sender.identifier?.rawValue else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
        dismiss()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        becameKeyOnce = true
    }

    func windowDidResignKey(_ notification: Notification) {
        if becameKeyOnce {
            dismiss()
        }
    }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
