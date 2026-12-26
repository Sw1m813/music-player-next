// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

// Independent AppKit smoke test. Run in a logged-in Mac session from apps/desktop:
// xcrun swiftc -parse-as-library macos/Runner/DesktopLyrics*.swift test/macos/desktop_lyrics_smoke.swift -o /tmp/sonara-lyrics-smoke
// /tmp/sonara-lyrics-smoke

import Cocoa

private final class PinchEvent: NSEvent {
  var amount: CGFloat = 0
  var testPhase: NSEvent.Phase = []
  override var phase: NSEvent.Phase { testPhase }
  override var magnification: CGFloat { amount }
  override var type: NSEvent.EventType { .magnify }
}

@main @MainActor
struct DesktopLyricsSmoke {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let suite = "Sonara.DesktopLyrics.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let overlay = DesktopLyrics(defaults: defaults)
    defer { overlay.close() }
    let labels = ["title": "Test", "show": "Show", "hide": "Hide", "lock": "Lock",
                  "unlock": "Unlock", "classic": "Classic", "card": "Card",
                  "size": "Size", "sizeHint": "Resize"]
    var events = [String]()
    var scales = [Double]()
    var seek = -1.0
    overlay.send = { name, args in
      if let action = args["action"] as? String { events.append(action) }
      if name == "onSeek", let fraction = args["fraction"] as? Double { seek = fraction }
      if name == "onResize", let value = args["windowScale"] as? Double { scales.append(value) }
    }
    overlay.configure(["labels": labels])
    overlay.setVisible(true)
    let window = app.windows.first { $0.contentView is DesktopLyricsView }!
    let view = window.contentView as! DesktopLyricsView
    precondition(!window.canBecomeKey && !window.canBecomeMain && window.isVisible)
    precondition(window.level == .floating && window.collectionBehavior.contains(.canJoinAllSpaces))

    func draw() -> NSBitmapImageRep {
      view.layoutSubtreeIfNeeded()
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: rep)
      return rep
    }
    func frame() -> Data { draw().representation(using: .png, properties: [:])! }
    overlay.update(["primary": "风 Wide", "translation": "Test", "positionMs": 600,
                    "cues": [[0, 1, 0, 400], [2, 6, 500, 1400]], "durationMs": 5000])
    let paused = frame()
    overlay.update(["positionMs": 950])
    precondition(frame() != paused, "The timed word did not change")
    overlay.update(["positionMs": 600])
    precondition(frame() == paused, "Seek failed to restore the previous highlight")

    let enter = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [],
                                       timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 1, trackingNumber: 0, userData: nil)!
    view.mouseEntered(with: enter)
    view.layoutSubtreeIfNeeded()
    let buttons = view.subviews.flatMap { $0.subviews.compactMap { $0 as? NSButton } }
    precondition(buttons.count == 6)
    for button in buttons.prefix(4) {
      let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
      precondition(view.hitTest(view.convert(center, from: button)) === button)
      button.sendAction(button.action, to: button.target)
    }
    precondition(events == ["prev", "togglePlay", "next", "toggleStyle"])
    let slider = view.subviews.compactMap { $0 as? NSSlider }.first!
    slider.doubleValue = 0.61
    slider.sendAction(slider.action, to: slider.target)
    precondition(abs(seek - 0.61) < 0.001)
    let grip = view.subviews.first { $0.identifier?.rawValue == "resize" } as! NSImageView
    precondition(!grip.isHidden && grip.image != nil && !slider.frame.intersects(grip.frame))
    func mouse(_ type: NSEvent.EventType, dx: CGFloat = 0, dy: CGFloat = 0, clicks: Int = 1) -> NSEvent {
      let point = NSPoint(x: grip.frame.midX + dx, y: grip.frame.midY + dy)
      return NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [],
        timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
        clickCount: clicks, pressure: 1)!
    }
    let initial = window.frame
    view.mouseDown(with: mouse(.leftMouseDown))
    view.mouseDragged(with: mouse(.leftMouseDragged, dx: initial.width / 4, dy: -initial.height / 4))
    precondition(abs(window.frame.width - initial.width * 1.25) < 1)
    precondition(abs(window.frame.height - initial.height * 1.25) < 1)
    precondition(window.frame.minX == initial.minX && window.frame.maxY == initial.maxY)
    precondition(scales.isEmpty, "A live resize must not flood the platform channel")
    view.mouseUp(with: mouse(.leftMouseUp))
    precondition(scales == [1.25])
    let resized = window.frame
    overlay.setVisible(false)
    overlay.setVisible(true)
    precondition(window.frame == resized, "The resized window jumped after reopening")
    view.mouseEntered(with: enter)
    view.layoutSubtreeIfNeeded()
    view.mouseDown(with: mouse(.leftMouseDown, clicks: 2))
    precondition(scales.last == 1 && window.frame.size == initial.size)
    let pinch = PinchEvent()
    pinch.testPhase = .began
    view.magnify(with: pinch)
    pinch.testPhase = .changed
    pinch.amount = -0.5
    view.magnify(with: pinch)
    pinch.testPhase = .ended
    view.magnify(with: pinch)
    precondition(scales == [1.25, 1, 0.75])
    precondition(window.frame.width == initial.width * 0.75)
    overlay.setLocked(true)
    precondition(window.ignoresMouseEvents && view.hitTest(.zero) == nil)
    pinch.testPhase = .changed
    pinch.amount = 0.5
    view.magnify(with: pinch)
    precondition(grip.isHidden && !view.resizing && scales.count == 3)
    let dock = overlay.makeMenu()!
    precondition(dock.items.first?.title == "Unlock")
    let sizes = dock.item(withTitle: "Size")!.submenu!
    precondition(sizes.item(withTag: 75)?.state == .on)
    sizes.performActionForItem(at: sizes.indexOfItem(withTag: 175))
    precondition(scales.last == 1.75 && window.ignoresMouseEvents)
    precondition(window.screen!.visibleFrame.contains(window.frame))
    dock.performActionForItem(at: 0)
    precondition(!window.ignoresMouseEvents)

    overlay.configure(["style": "classic", "bgOpacity": 0.0, "labels": labels])
    precondition(draw().colorAt(x: 50, y: 30)?.alphaComponent == 0, "Unexpected glass backdrop")
    // A shadow on the entire CTLine used to leave vertical bars in spaces
    // and after the last word even before the first timestamp.
    for scale in [0.75, 1.0, 1.75] {
      for stroke in [false, true] {
        func glowFrame(_ glow: Bool, _ ms: Int) -> Data {
          overlay.configure(["style": "classic", "windowScale": scale, "bgOpacity": 0.0,
                             "glow": glow, "textStroke": stroke, "labels": labels])
          overlay.update(["primary": "Wide sky sky", "translation": "Test", "positionMs": ms,
                          "cues": [[0, 4, 100, 300], [5, 8, 400, 600], [9, 12, 700, 900]]])
          return frame()
        }
        precondition(glowFrame(false, 0) == glowFrame(true, 0), "Pending glyphs emitted light")
        precondition(glowFrame(false, 650) != glowFrame(true, 650), "Sung glyphs lost their glow")
        precondition(window.screen!.visibleFrame.contains(window.frame))
      }
    }
    overlay.setVisible(false)
    precondition(!window.isVisible)
    print("Desktop lyrics smoke test passed")
  }
}
