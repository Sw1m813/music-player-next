// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

// Independent AppKit smoke test. Run in a logged-in Mac session from apps/desktop:
// xcrun swiftc -parse-as-library macos/Runner/DesktopLyrics*.swift test/macos/desktop_lyrics_smoke.swift -o /tmp/sonara-lyrics-smoke
// /tmp/sonara-lyrics-smoke

import Cocoa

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
                  "unlock": "Unlock", "classic": "Classic", "card": "Card"]
    var events = [String]()
    var seek = -1.0
    overlay.send = { name, args in
      if let action = args["action"] as? String { events.append(action) }
      if name == "onSeek", let fraction = args["fraction"] as? Double { seek = fraction }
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
    overlay.setLocked(true)
    precondition(window.ignoresMouseEvents && view.hitTest(.zero) == nil)
    let dock = overlay.makeMenu()!
    precondition(dock.items.first?.title == "Unlock")
    dock.performActionForItem(at: 0)
    precondition(!window.ignoresMouseEvents)

    overlay.configure(["style": "classic", "bgOpacity": 0.0, "labels": labels])
    precondition(draw().colorAt(x: 50, y: 30)?.alphaComponent == 0, "Unexpected glass backdrop")
    overlay.setVisible(false)
    precondition(!window.isVisible)
    print("Desktop lyrics smoke test passed")
  }
}
