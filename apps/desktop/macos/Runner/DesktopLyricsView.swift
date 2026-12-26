// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import CoreText

private struct LyricsStyle {
  let card, cover, progress, translation, bold, stroke, glow, dark: Bool
  let size, width, opacity, radius, coverRadius: CGFloat
  let background, border, text, secondary, active, inactive, progressColor: NSColor
  let family: String

  init(_ values: [String: Any] = [:]) {
    func number(_ key: String, _ fallback: CGFloat) -> CGFloat {
      CGFloat((values[key] as? NSNumber)?.doubleValue ?? Double(fallback))
    }
    func color(_ key: String, _ fallback: NSColor) -> NSColor {
      guard let argb = (values[key] as? NSNumber)?.uint32Value, argb != 0 else { return fallback }
      return NSColor(srgbRed: CGFloat((argb >> 16) & 255) / 255,
                     green: CGFloat((argb >> 8) & 255) / 255, blue: CGFloat(argb & 255) / 255,
                     alpha: CGFloat(argb >> 24) / 255)
    }
    card = values["style"] as? String != "classic"
    cover = card && values["showCover"] as? Bool != false
    progress = card && values["showProgress"] as? Bool != false
    translation = values["showTranslation"] as? Bool != false
    bold = values["boldFont"] as? Bool != false
    stroke = values["textStroke"] as? Bool != false
    glow = values["glow"] as? Bool == true
    dark = values["isDark"] as? Bool != false
    size = min(56, max(16, number("fontSize", 28)))
    width = min(1.4, max(0.75, number("widthScale", 1)))
    opacity = min(1, max(0, number("bgOpacity", 0.88)))
    radius = number("cornerRadius", 18)
    coverRadius = number("coverRadius", 12)
    family = values["fontFamily"] as? String ?? ""
    background = color("bgArgb", .black)
    border = color("borderArgb", .white.withAlphaComponent(0.16))
    text = color("textArgb", .white)
    secondary = color("secondaryArgb", text.withAlphaComponent(0.74))
    active = color("activeArgb", text)
    inactive = color("inactiveArgb", text.withAlphaComponent(card ? 0.42 : 0.56))
    progressColor = color("progressArgb", active)
  }

  func font(_ pointSize: CGFloat) -> NSFont {
    if !family.isEmpty, let font = NSFont(name: family, size: pointSize) {
      return bold ? NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) : font
    }
    return .systemFont(ofSize: pointSize, weight: bold ? .bold : .medium)
  }
}

/// One shaped Core Text line. Ranges arrive in UTF-16, just like CTLine
/// indices. Glyph measurement happens on a change of text, font, or width.
private final class SungLineView: NSView {
  private struct Piece {
    let left, right: CGFloat
    let start, end: Double
    var width: CGFloat { abs(right - left) }
    var x: CGFloat { min(left, right) }
  }
  private var layoutLine: CTLine?
  private var outlineLine: CTLine?
  private var pieces = [Piece]()
  private var style = LyricsStyle()
  private var width: CGFloat = 0
  private var ascent: CGFloat = 0
  private var descent: CGFloat = 0
  private var scale: CGFloat = 1
  private var reduceMotion = false
  var time: Double = 0 { didSet { needsDisplay = true } }
  var lastCueEnd: Double { pieces.last?.end ?? 0 }

  func hasMotion(at ms: Double) -> Bool {
    pieces.contains { $0.end > ms && $0.start < ms + 250 }
  }

  func configure(text: String, cues: [[Int]], style: LyricsStyle) {
    self.style = style
    reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var attributes: [NSAttributedString.Key: Any] = [
      .font: style.font(style.size),
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]
    let value = NSAttributedString(string: text, attributes: attributes)
    let line = CTLineCreateWithAttributedString(value)
    layoutLine = line
    outlineLine = nil
    if style.stroke {
      attributes[.strokeWidth] = 3.0
      attributes[.strokeColor] = (style.dark ? NSColor.black : .white).withAlphaComponent(0.6)
      outlineLine = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }
    width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
    // A logical boundary can have two positions at a bidi transition. Use
    // the leading and trailing edges of the characters inside this word.
    var leading = [Int: CGFloat]()
    var trailing = [Int: CGFloat]()
    CTLineEnumerateCaretOffsets(line) { x, index, first, _ in
      if first { leading[index] = x } else { trailing[index] = x }
    }
    pieces = cues.compactMap { cue in
      guard cue.count == 4, cue[0] >= 0, cue[1] > cue[0], cue[1] <= value.length,
            cue[2] < cue[3] else { return nil }
      let start = leading[cue[0]] ?? CTLineGetOffsetForStringIndex(line, cue[0], nil)
      let end = trailing[cue[1] - 1] ?? CTLineGetOffsetForStringIndex(line, cue[1], nil)
      guard start != end else { return nil }
      return Piece(left: start, right: end, start: Double(cue[2]), end: Double(cue[3]))
    }
    // Fit a slightly long line. For longer timed lines, pan with the words
    // instead of shrinking the type until it is no longer legible.
    let fit = max(1, bounds.width - 8) / max(1, width)
    scale = min(1, pieces.isEmpty ? fit : max(0.78, fit))
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
    setAccessibilityLabel(text)
    needsDisplay = true
  }

  private func horizontalOffset(_ available: CGFloat) -> CGFloat {
    let excess = width - available
    if excess <= 0 { return style.card ? 0 : -excess / 2 }
    var focus = pieces.first?.left ?? 0
    for p in pieces where time >= p.start {
      let fraction = min(1, (time - p.start) / (p.end - p.start))
      focus = p.left + (p.right - p.left) * fraction
    }
    if reduceMotion { focus = floor(focus / available) * available + available / 2 }
    return -min(excess, max(0, focus - available / 2))
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let ctx = NSGraphicsContext.current?.cgContext, let line = layoutLine else { return }
    let available = (bounds.width - 8) / scale
    let x = horizontalOffset(available)
    let baseline = (bounds.height / scale - ascent + descent) / 2
    let y = -baseline
    let h = bounds.height / scale
    let visible = CGRect(x: -x - 4, y: y, width: available + 8, height: h)
    let foreground = pieces.isEmpty ? style.text : style.active
    ctx.saveGState()
    ctx.clip(to: bounds)
    let fadeLeft = x < -0.5
    let fadeRight = width + x > available + 0.5
    if fadeLeft || fadeRight { ctx.beginTransparencyLayer(auxiliaryInfo: nil) }
    ctx.saveGState()
    defer {
      ctx.restoreGState()
      if fadeLeft || fadeRight {
        let solid = NSColor.white.cgColor
        let clear = NSColor.clear.cgColor
        let colors = [fadeLeft ? clear : solid, solid, solid, fadeRight ? clear : solid] as CFArray
        if let mask = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: colors, locations: [0, 0.075, 0.925, 1]) {
          ctx.setBlendMode(.destinationIn)
          ctx.drawLinearGradient(mask, start: .zero, end: CGPoint(x: bounds.width, y: 0), options: [])
        }
        ctx.endTransparencyLayer()
      }
      ctx.restoreGState()
    }
    ctx.translateBy(x: 4 + x * scale, y: baseline * scale)
    ctx.scaleBy(x: scale, y: scale)
    ctx.textMatrix = .identity
    ctx.setShouldAntialias(true)
    let shadow = (style.dark ? NSColor.black : .white).withAlphaComponent(0.86)
    func drawText(_ color: NSColor) {
      ctx.setFillColor(color.cgColor)
      ctx.textPosition = .zero
      CTLineDraw(line, ctx)
    }
    func clip(_ p: Piece) -> CGRect {
      CGRect(x: p.x, y: y, width: p.width, height: h)
    }
    func drawOutline() {
      guard let outline = outlineLine else { return }
      // Subtract the glyph fill before drawing the contour. A fill-and-
      // stroke line would outline the overlapping strokes inside CJK glyphs.
      ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      ctx.textPosition = .zero
      CTLineDraw(outline, ctx)
      ctx.setBlendMode(.destinationOut)
      drawText(.white)
      ctx.endTransparencyLayer()
    }

    var unlit = [CGRect]()
    var singing = [Piece]()
    for p in pieces {
      if time <= p.start { unlit.append(clip(p)) }
      else if time < p.end { singing.append(p) }
    }

    if style.stroke {
      ctx.saveGState()
      ctx.addRect(visible)
      for p in singing { ctx.addRect(clip(p)) }
      ctx.clip(using: .evenOdd)
      drawOutline()
      ctx.restoreGState()
      ctx.setShadow(offset: .zero, blur: 3, color: shadow.cgColor)
    }
    ctx.saveGState()
    ctx.setShouldAntialias(false)
    ctx.addRect(visible)
    for rect in unlit { ctx.addRect(rect) }
    for p in singing { ctx.addRect(clip(p)) }
    ctx.clip(using: .evenOdd)
    ctx.setShouldAntialias(true)
    if style.glow {
      ctx.setShadow(offset: .zero, blur: 8, color: foreground.withAlphaComponent(0.5).cgColor)
    }
    drawText(foreground)
    ctx.restoreGState()

    if !unlit.isEmpty {
      ctx.saveGState()
      ctx.setShouldAntialias(false)
      ctx.clip(to: unlit)
      ctx.setShouldAntialias(true)
      drawText(style.inactive)
      ctx.restoreGState()
    }

    for p in singing {
      let duration = p.end - p.start
      let fraction = (time - p.start) / duration
      let pulse = reduceMotion ? 0 : sin(.pi * fraction) * min(1, max(0.25, duration / 650))
      let lift = style.size * 0.075 * pulse
      let feather = min(p.width * 0.42, style.size * 0.36)
      let direction: CGFloat = p.right > p.left ? 1 : -1
      let edge = p.left + direction * ((p.width + feather * 2) * fraction - feather)
      let bright = foreground.blended(withFraction: 0.16 * pulse, of: .white) ?? foreground
      let colors = [bright.cgColor, style.inactive.cgColor] as CFArray
      guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: colors, locations: [0, 1]) else { continue }
      ctx.saveGState()
      ctx.translateBy(x: 0, y: lift)
      if style.stroke {
        ctx.saveGState()
        ctx.clip(to: clip(p))
        drawOutline()
        ctx.restoreGState()
      }
      if pulse > 0.05 {
        ctx.setShadow(offset: .zero, blur: style.size * 0.24,
                      color: bright.withAlphaComponent((style.glow ? 0.85 : 0.55) * pulse).cgColor)
      }
      ctx.beginTransparencyLayer(in: clip(p).insetBy(dx: -16, dy: -16), auxiliaryInfo: nil)
      ctx.setShouldAntialias(false)
      ctx.clip(to: clip(p))
      ctx.setShouldAntialias(true)
      drawText(.white)
      ctx.setBlendMode(.sourceIn)
      ctx.drawLinearGradient(gradient, start: CGPoint(x: edge - direction * feather, y: 0),
                             end: CGPoint(x: edge + direction * feather, y: 0),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      ctx.endTransparencyLayer()
      ctx.restoreGState()
    }
  }
}

private final class LyricProgressCell: NSSliderCell {
  var tint: NSColor = .white
  var track: NSColor = .gray
  var hover = false

  override func drawBar(inside rect: NSRect, flipped: Bool) {
    let bar = NSRect(x: rect.minX, y: rect.midY - 1.5, width: rect.width, height: 3)
    let path = NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5)
    track.setFill()
    path.fill()
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    tint.setFill()
    NSRect(x: bar.minX, y: bar.minY, width: bar.width * doubleValue, height: bar.height).fill()
    NSGraphicsContext.restoreGraphicsState()
  }

  override func drawKnob(_ knobRect: NSRect) {
    if hover || isHighlighted {
      tint.setFill()
      NSBezierPath(ovalIn: NSRect(x: knobRect.midX - 4, y: knobRect.midY - 4, width: 8, height: 8)).fill()
    }
  }
}

final class DesktopLyricsView: NSView {
  var action: ((String) -> Void)?
  var seek: ((Double) -> Void)?
  var contextMenu: (() -> NSMenu?)?
  private var style = LyricsStyle()
  private var labels = [String: String]()
  private var primary = ""
  private var translation = ""
  private var subtitle = ""
  private var cues = [[Int]]()
  private var locked = false
  private var hover = false
  private var visible = false
  private var playing = false
  private var running = false
  private var position: Double = 0
  private var reference: CFTimeInterval = 0
  private var timer: Timer?
  private var tracking: NSTrackingArea?
  private let effect: NSView
  private let tint = NSView()
  private let cover = NSImageView()
  private let main = SungLineView()
  private let second = NSTextField(labelWithString: "")
  private let toolbar = NSView()
  private let progress = NSSlider()
  private let sliderCell = LyricProgressCell()
  private var buttons = [NSButton]()
  private var artwork: NSImage?
  var card: Bool { style.card }

  var preferredSize: NSSize {
    let width: CGFloat = (card ? 560 : 760) * style.width
    let height = max(40, 1.52 * style.size) + max(30, 0.84 * style.size) +
        (style.progress ? 36 : 24)
    return NSSize(width: ceil(width), height: ceil(height))
  }

  override init(frame: NSRect) {
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView()
      glass.style = .regular
      effect = glass
    } else {
      let blur = NSVisualEffectView()
      blur.blendingMode = .behindWindow
      blur.material = .hudWindow
      blur.state = .active
      effect = blur
    }
    super.init(frame: frame)
    wantsLayer = true
    for view in [effect, tint, cover, main, second, toolbar, progress] {
      view.wantsLayer = true
      addSubview(view)
    }
    cover.imageScaling = .scaleProportionallyUpOrDown
    cover.layer?.masksToBounds = true
    cover.setAccessibilityElement(false)
    second.maximumNumberOfLines = 1
    second.lineBreakMode = .byTruncatingTail
    progress.cell = sliderCell
    progress.minValue = 0
    progress.maxValue = 1
    progress.isContinuous = false
    progress.target = self
    progress.action = #selector(seekFromBar)
    toolbar.layer?.cornerRadius = 15
    for name in ["prev", "togglePlay", "next", "toggleStyle", "lock", "hide"] {
      let button = NSButton(title: "", target: self, action: #selector(buttonPressed(_:)))
      button.identifier = NSUserInterfaceItemIdentifier(name)
      button.isBordered = false
      button.imagePosition = .imageOnly
      button.focusRingType = .none
      toolbar.addSubview(button)
      buttons.append(button)
    }
    toolbar.isHidden = true
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func configure(_ values: [String: Any], labels: [String: String]) {
    self.labels = labels
    style = LyricsStyle(values)
    setAccessibilityLabel(labels["title"])
    updateButtons()
    refreshAppearance()
  }

  func refreshAppearance() {
    appearance = NSAppearance(named: style.dark ? .darkAqua : .aqua)
    if #available(macOS 26, *), let glass = effect as? NSGlassEffectView {
      glass.cornerRadius = style.radius
      glass.tintColor = style.background.withAlphaComponent(0.18)
    } else {
      effect.layer?.cornerRadius = style.radius
      effect.layer?.masksToBounds = true
    }
    tint.layer?.cornerRadius = style.radius
    tint.layer?.borderColor = style.border.cgColor
    tint.layer?.borderWidth = 0.75
    cover.layer?.cornerRadius = style.coverRadius
    setCover(artwork)
    second.textColor = style.secondary
    second.font = .systemFont(ofSize: max(12, style.size * 0.55), weight: .medium)
    second.alignment = card ? .left : .center
    second.stringValue = secondaryText
    sliderCell.tint = style.progressColor
    sliderCell.track = style.text.withAlphaComponent(0.2)
    progress.setAccessibilityLabel(labels["progress"])
    toolbar.layer?.backgroundColor = style.background.withAlphaComponent(0.8).cgColor
    refreshHover()
    needsLayout = true
  }

  private var secondaryText: String {
    if style.translation && !translation.isEmpty { return translation }
    return card ? subtitle : ""
  }

  func setCover(_ image: NSImage?) {
    artwork = image
    cover.imageScaling = image == nil ? .scaleNone : .scaleProportionallyUpOrDown
    cover.image = image ?? NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: 24, weight: .medium))
    cover.contentTintColor = image == nil ? style.active : nil
    cover.layer?.backgroundColor = style.text.withAlphaComponent(0.1).cgColor
  }

  func update(_ values: [String: Any]) {
    if let text = values["primary"] as? String {
      let wasSingleLine = secondaryText.isEmpty
      primary = text
      translation = values["translation"] as? String ?? ""
      subtitle = values["subtitle"] as? String ?? ""
      cues = values["cues"] as? [[Int]] ?? []
      second.stringValue = secondaryText
      if !card && wasSingleLine != secondaryText.isEmpty { needsLayout = true }
      main.configure(text: primary, cues: cues, style: style)
    }
    if let next = values["playing"] as? Bool, next != playing {
      playing = next
      updateButtons()
    }
    if let duration = values["durationMs"] as? NSNumber {
      progress.isEnabled = duration.doubleValue > 0
    }
    if !sliderCell.isHighlighted, let fraction = values["songProgress"] as? Double {
      progress.doubleValue = fraction
    }
    running = values["running"] as? Bool == true
    position = (values["positionMs"] as? NSNumber)?.doubleValue ?? 0
    reference = CACurrentMediaTime()
    if !cues.isEmpty { main.time = position }
    syncTimer()
  }

  func setVisible(_ value: Bool) {
    visible = value
    if !value { hover = false }
    refreshHover()
    syncTimer()
  }

  func setLocked(_ value: Bool) {
    locked = value
    if value { hover = false }
    if !card && secondaryText.isEmpty { needsLayout = true }
    refreshHover()
  }

  // Repaint only the lyric layer, never the material, artwork or controls.
  // A stalled player cannot advance the words by more than 250 ms.
  private func syncTimer() {
    guard visible, running, main.hasMotion(at: position) else { return stopTimer() }
    guard timer == nil else { return }
    let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
      guard let self = self else { return timer.invalidate() }
      let delta = (CACurrentMediaTime() - self.reference) * 1000
      self.main.time = self.position + min(delta, 250)
      if delta >= 250 || self.main.time >= self.main.lastCueEnd { self.stopTimer() }
    }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func stopTimer() {
    timer?.invalidate()
    timer = nil
  }

  private func updateButtons() {
    let symbols = ["backward.fill", playing ? "pause.fill" : "play.fill", "forward.fill",
                   "rectangle.on.rectangle", "lock.fill", "xmark"]
    for (i, button) in buttons.enumerated() {
      let key = i == 1 ? (playing ? "pause" : "play") : button.identifier?.rawValue ?? ""
      let label = labels[key]
      button.toolTip = label
      button.setAccessibilityLabel(label)
      button.image = NSImage(systemSymbolName: symbols[i], accessibilityDescription: label)?
        .withSymbolConfiguration(.init(pointSize: i < 3 ? 14 : 12, weight: .semibold))
      button.contentTintColor = style.text
    }
  }

  private func refreshHover() {
    let controls = hover && !locked
    toolbar.isHidden = !controls
    second.isHidden = controls
    sliderCell.hover = controls
    progress.needsDisplay = true
    let opacity = style.opacity * (card || controls ? 1 : (locked ? 0 : 0.55))
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    // Glass can leave its backdrop in the window even when hidden. Detach
    // the material entirely for a fully transparent or text-only overlay.
    if opacity <= 0 || reduce {
      if effect.superview != nil { effect.removeFromSuperview() }
    } else if effect.superview == nil {
      addSubview(effect, positioned: .below, relativeTo: tint)
    }
    effect.alphaValue = opacity
    tint.isHidden = opacity <= 0
    tint.alphaValue = reduce ? 1 : opacity
    tint.layer?.backgroundColor = style.background.withAlphaComponent(reduce ? 1 : 0.40).cgColor
  }

  override func layout() {
    super.layout()
    effect.frame = bounds
    tint.frame = bounds
    let bottom: CGFloat = style.progress ? 22 : 12
    let side = min(96, bounds.height - bottom - 14)
    cover.isHidden = !style.cover
    cover.frame = NSRect(x: 16, y: bottom, width: side, height: side)
    let start = style.cover ? side + 30 : 16
    let width = bounds.width - start - 16
    let subHeight = max(30, 0.84 * style.size)
    let center = !card && secondaryText.isEmpty && !hover
    main.frame = NSRect(x: start, y: center ? 0 : bottom + subHeight, width: width,
                        height: center ? bounds.height : bounds.height - bottom - subHeight - 10)
    main.configure(text: primary, cues: cues, style: style)
    second.frame = NSRect(x: start + 5, y: bottom + (subHeight - second.intrinsicContentSize.height) / 2,
                          width: width - 10, height: second.intrinsicContentSize.height)
    let buttonWidth = min(36, (width - 10) / CGFloat(buttons.count))
    let toolbarWidth = CGFloat(buttons.count) * buttonWidth + 10
    toolbar.frame = NSRect(x: card ? start : (bounds.width - toolbarWidth) / 2,
                           y: bottom + subHeight / 2 - 15, width: toolbarWidth, height: 30)
    for (i, button) in buttons.enumerated() {
      button.frame = NSRect(x: 5 + CGFloat(i) * buttonWidth, y: 0, width: buttonWidth, height: 30)
    }
    progress.isHidden = !style.progress
    progress.frame = NSRect(x: 15, y: 2, width: bounds.width - 30, height: 18)
    syncTimer()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let old = tracking { removeTrackingArea(old) }
    let next = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                              owner: self, userInfo: nil)
    addTrackingArea(next)
    tracking = next
  }

  override func mouseEntered(with event: NSEvent) {
    guard !locked else { return }
    hover = true
    refreshHover()
    if !card && secondaryText.isEmpty { needsLayout = true }
  }

  override func mouseExited(with event: NSEvent) {
    hover = false
    refreshHover()
    if !card && secondaryText.isEmpty { needsLayout = true }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !locked, let hit = super.hitTest(point) else { return nil }
    return hit is NSButton || hit is NSSlider ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
  override func menu(for event: NSEvent) -> NSMenu? { contextMenu?() }

  @objc private func buttonPressed(_ button: NSButton) {
    if let name = button.identifier?.rawValue { action?(name) }
  }

  @objc private func seekFromBar() { seek?(progress.doubleValue) }
}
