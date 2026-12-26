// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import ImageIO

/// Owned by the main Flutter engine. A non-activating panel must not take
/// keyboard focus from the application the listener is working in.
private final class LyricsPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopLyrics: NSObject {
  private let defaults: UserDefaults
  private let positionKey = "Sonara.DesktopLyrics.position"
  private let lockKey = "Sonara.DesktopLyrics.locked"
  private var panel: LyricsPanel?
  private let surface = DesktopLyricsView(frame: .zero)
  private var labels = [String: String]()
  private var positioning = false
  private(set) var locked: Bool
  private(set) var visible = false
  var send: ((String, [String: Any]) -> Void)?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    locked = defaults.bool(forKey: lockKey)
    super.init()
    surface.action = { [weak self] in self?.performAction($0) }
    surface.seek = { [weak self] in self?.send?("onSeek", ["fraction": $0]) }
    surface.contextMenu = { [weak self] in self?.makeMenu() }
    NotificationCenter.default.addObserver(
      self, selector: #selector(screensChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(accessibilityChanged),
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
  }

  func configure(_ values: [String: Any]) {
    let first = labels.isEmpty
    labels = values["labels"] as? [String: String] ?? [:]
    surface.configure(values, labels: labels)
    if visible { positionPanel() }
    if first { reportState() }
  }

  func update(_ values: [String: Any]) {
    surface.update(values)
  }

  func setCover(_ data: Data?) {
    // Bound the decoded artwork to the displayed size, even for large JPEGs.
    guard let data = data, !data.isEmpty,
          let source = CGImageSourceCreateWithData(data as CFData, nil),
          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 256
          ] as CFDictionary) else { return surface.setCover(nil) }
    surface.setCover(NSImage(cgImage: thumbnail, size: .zero))
  }

  func setLocked(_ value: Bool) {
    locked = value
    defaults.set(value, forKey: lockKey)
    panel?.ignoresMouseEvents = value
    surface.setLocked(value)
    reportState()
  }

  func setVisible(_ value: Bool) {
    visible = value
    if value {
      if panel == nil {
        let p = LyricsPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.hasShadow = false
        p.contentView = surface
        p.acceptsMouseMovedEvents = true
        panel = p
        NotificationCenter.default.addObserver(
          self, selector: #selector(panelMoved), name: NSWindow.didMoveNotification, object: p)
      }
      positionPanel()
      panel?.ignoresMouseEvents = locked
      panel?.orderFrontRegardless()
      surface.setLocked(locked)
    } else {
      panel?.orderOut(nil)
    }
    surface.setVisible(value)
    reportState()
  }

  @objc func close(_ notification: Notification? = nil) {
    surface.setVisible(false)
    visible = false
    panel?.close()
    panel = nil
  }

  private func reportState() {
    send?("onStateChanged", ["visible": visible, "locked": locked])
  }

  @objc private func accessibilityChanged() {
    surface.refreshAppearance()
  }

  @objc private func screensChanged() {
    if visible { positionPanel() }
  }

  @objc private func panelMoved() {
    guard !positioning, let frame = panel?.frame else { return }
    // A bottom-centre anchor survives changes of style, font and screen scale.
    defaults.set([frame.midX, frame.minY], forKey: positionKey)
  }

  private func positionPanel() {
    guard let panel = panel, let main = NSScreen.main else { return }
    let saved = defaults.array(forKey: positionKey) as? [CGFloat]
    let anchor = saved.flatMap { $0.count == 2 ? NSPoint(x: $0[0], y: $0[1]) : nil }
    let target = anchor.flatMap { point in NSScreen.screens.first { $0.frame.contains(point) } }
    let frame = (target ?? main).visibleFrame.insetBy(dx: 6, dy: 6)
    let size = surface.preferredSize
    let w = min(size.width, frame.width)
    let h = min(size.height, frame.height)
    let x = target == nil ? frame.midX : anchor?.x ?? frame.midX
    let y = target == nil ? frame.minY + 46 : anchor?.y ?? frame.minY
    let next = NSRect(x: min(max(x - w / 2, frame.minX), frame.maxX - w),
                      y: min(max(y, frame.minY), frame.maxY - h), width: w, height: h)
    positioning = true
    panel.title = labels["title"] ?? ""
    panel.setFrame(next.integral, display: true)
    positioning = false
  }

  /// The Dock remains interactive even when the panel is click-through.
  func makeMenu() -> NSMenu? {
    guard !labels.isEmpty else { return nil }
    let menu = NSMenu()
    func add(_ action: String, _ key: String) {
      guard let title = labels[key] else { return }
      let item = menu.addItem(withTitle: title, action: #selector(menuAction(_:)), keyEquivalent: "")
      item.representedObject = action
      item.target = self
    }
    if visible {
      add("lock", locked ? "unlock" : "lock")
      add("toggleStyle", surface.card ? "classic" : "card")
      menu.addItem(.separator())
      add("hide", "hide")
    } else {
      add("show", "show")
    }
    return menu
  }

  @objc private func menuAction(_ item: NSMenuItem) {
    if let action = item.representedObject as? String { performAction(action) }
  }

  private func performAction(_ name: String) {
    switch name {
    case "lock": setLocked(!locked)
    case "hide": setVisible(false)
    case "show": setVisible(true)
    default: send?("onAction", ["action": name])
    }
  }
}
