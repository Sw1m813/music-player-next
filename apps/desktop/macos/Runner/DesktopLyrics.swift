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
  private var windowScale: CGFloat = 1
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
    surface.resize = { [weak self] scale, topLeft, finished in
      self?.resize(scale, topLeft: topLeft, finished: finished)
    }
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
    if !surface.resizing, let scale = values["windowScale"] as? NSNumber, scale.doubleValue.isFinite {
      windowScale = Self.clampScale(CGFloat(scale.doubleValue))
    }
    surface.configure(values, labels: labels)
    if visible && !surface.resizing { positionPanel() }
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
            kCGImageSourceThumbnailMaxPixelSize: 384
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
    surface.finishResize()
    if visible { positionPanel() }
  }

  @objc private func panelMoved() {
    guard !positioning, !surface.resizing, let frame = panel?.frame else { return }
    // A bottom-centre anchor survives changes of style, font and screen scale.
    defaults.set([frame.midX, frame.minY], forKey: positionKey)
  }

  static func clampScale(_ value: CGFloat) -> CGFloat { min(1.75, max(0.75, value)) }

  private func resize(_ scale: CGFloat, topLeft: NSPoint? = nil, finished: Bool = true) {
    guard scale.isFinite else { return }
    windowScale = Self.clampScale(scale)
    positionPanel(topLeft: topLeft)
    // Keep live resizing on the AppKit thread. Dart owns the persisted
    // setting, so send just the final value rather than one message per frame.
    if finished {
      if topLeft != nil { panelMoved() }
      send?("onResize", ["windowScale": Double(windowScale)])
    }
  }

  private func positionPanel(topLeft: NSPoint? = nil) {
    guard let panel = panel, let main = NSScreen.main else { return }
    let saved = defaults.array(forKey: positionKey) as? [CGFloat]
    let anchor = saved.flatMap { $0.count == 2 ? NSPoint(x: $0[0], y: $0[1]) : nil }
    let target = (topLeft ?? anchor).flatMap { point in NSScreen.screens.first { $0.frame.contains(point) } }
    let frame = (target ?? main).visibleFrame.insetBy(dx: 6, dy: 6)
    let size = surface.baseSize
    // Fit small displays without losing the requested size on a larger one.
    let scale = min(windowScale, frame.width / size.width, frame.height / size.height)
    let w = min((size.width * scale).rounded(), frame.width)
    let h = min((size.height * scale).rounded(), frame.height)
    let center = target == nil ? frame.midX : anchor?.x ?? frame.midX
    let x = topLeft?.x ?? center - w / 2
    let y = topLeft.map { $0.y - h } ?? (target == nil ? frame.minY + 46 : anchor?.y ?? frame.minY)
    let next = NSRect(x: min(max(x.rounded(), frame.minX), frame.maxX - w),
                      y: min(max(y.rounded(), frame.minY), frame.maxY - h), width: w, height: h)
    positioning = true
    panel.title = labels["title"] ?? ""
    surface.setScale(scale)
    if panel.frame != next { panel.setFrame(next, display: true) }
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
      if let title = labels["size"] {
        let sizes = NSMenu(title: title)
        for value in [75, 100, 125, 150, 175] {
          let text = NumberFormatter.localizedString(from: NSNumber(value: Double(value) / 100), number: .percent)
          let item = sizes.addItem(withTitle: text, action: #selector(sizeAction(_:)), keyEquivalent: "")
          item.tag = value
          item.target = self
          item.state = Int((windowScale * 100).rounded()) == value ? .on : .off
        }
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sizes
      }
      menu.addItem(.separator())
      add("hide", "hide")
    } else {
      add("show", "show")
    }
    return menu
  }

  @objc private func sizeAction(_ item: NSMenuItem) {
    resize(CGFloat(item.tag) / 100)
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
