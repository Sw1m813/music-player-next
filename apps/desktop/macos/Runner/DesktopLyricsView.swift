// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import CoreText

private struct LyricsStyle {
  let card, cover, progress, translation, bold, stroke, glow, dark: Bool
  let baseFontSize, width, opacity, radius, coverRadius: CGFloat
  var zoom: CGFloat = 1
  var size: CGFloat { baseFontSize * zoom }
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
    baseFontSize = min(56, max(16, number("fontSize", 28)))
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
  // Reserve the same breathing room with glow on or off so toggling it
  // cannot change the text scale, start position or scrolling threshold.
  var gutter: CGFloat { max(4 * style.zoom, style.size * 0.28) }
  private var availableWidth: CGFloat { max(1, bounds.width - 2 * gutter) }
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
    let fit = availableWidth / max(1, width)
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
    let available = availableWidth / scale
    let x = horizontalOffset(available)
    let baseline = (bounds.height / scale - ascent + descent) / 2
    let y = -baseline
    let h = bounds.height / scale
    let visible = CGRect(x: -x - gutter / scale, y: y, width: bounds.width / scale, height: h)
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
    ctx.translateBy(x: gutter + x * scale, y: baseline * scale)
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
      // Include overhanging glyphs at either end of the shaped line.
      let left = p.x < 0.5 ? p.x - style.size : p.x
      let right = p.x + p.width > width - 0.5 ? p.x + p.width + style.size : p.x + p.width
      return CGRect(x: left, y: y, width: right - left, height: h)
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

    var lit = [CGRect]()
    var unlit = [CGRect]()
    var singing = [Piece]()
    for p in pieces {
      if time <= p.start { unlit.append(clip(p)) }
      else if time < p.end { singing.append(p) }
      else { lit.append(clip(p)) }
    }

    if style.stroke {
      ctx.saveGState()
      ctx.setShadow(offset: .zero, blur: 3, color: shadow.cgColor)
      ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      ctx.addRect(visible)
      for p in singing { ctx.addRect(clip(p)) }
      ctx.clip(using: .evenOdd)
      drawOutline()
      ctx.endTransparencyLayer()
      ctx.restoreGState()
    }

    // Quartz shadows are computed before clipping. Build the alpha mask
    // inside a group so only sung glyphs emit light, including at the ends
    // of the line and in the gaps between words.
    if pieces.isEmpty || !lit.isEmpty {
      ctx.saveGState()
      if style.glow {
        ctx.setShadow(offset: .zero, blur: min(8, style.size * 0.32),
                      color: foreground.withAlphaComponent(0.5).cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      }
      if lit.count < pieces.count {
        ctx.setShouldAntialias(false)
        ctx.clip(to: lit)
        ctx.setShouldAntialias(true)
      }
      drawText(foreground)
      if style.glow { ctx.endTransparencyLayer() }
      ctx.restoreGState()
    }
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
      let bright = foreground.blended(withFraction: 0.16 * pulse, of: style.dark ? .white : .black) ?? foreground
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
      let word = clip(p)
      // Hand the moving halo off to the resting glow without a flash at
      // the end of a word. The unlit half of the sweep casts no shadow.
      let strength = style.glow ? min(0.9, 0.5 * fraction + 0.6 * pulse) : 0
      func paintSweep(_ rect: CGRect, glow: Bool) {
        guard rect.width > 0 else { return }
        ctx.saveGState()
        if glow {
          let blur = min(8, style.size * 0.32)
          ctx.setShadow(offset: .zero, blur: blur + (style.size * 0.24 - blur) * pulse,
                        color: bright.withAlphaComponent(strength).cgColor)
        }
        ctx.beginTransparencyLayer(in: rect.insetBy(dx: -1, dy: -1), auxiliaryInfo: nil)
        ctx.setShouldAntialias(false)
        ctx.clip(to: rect)
        ctx.setShouldAntialias(true)
        drawText(.white)
        ctx.setBlendMode(.sourceIn)
        ctx.drawLinearGradient(gradient, start: CGPoint(x: edge - direction * feather, y: 0),
                               end: CGPoint(x: edge + direction * feather, y: 0),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.endTransparencyLayer()
        ctx.restoreGState()
      }
      if strength > 0.01 {
        let boundary = min(word.maxX, max(word.minX, edge))
        let (sung, pending) = word.divided(atDistance: direction > 0
          ? boundary - word.minX : word.maxX - boundary, from: direction > 0 ? .minXEdge : .maxXEdge)
        paintSweep(sung, glow: true)
        paintSweep(pending, glow: false)
      } else {
        paintSweep(word, glow: false)
      }
      ctx.restoreGState()
    }
  }
}

private final class LyricProgressCell: NSSliderCell {
  var tint: NSColor = .white
  var track: NSColor = .gray
  var hover = false
  var zoom: CGFloat = 1

  override func drawBar(inside rect: NSRect, flipped: Bool) {
    let radius = 1.5 * zoom
    let bar = NSRect(x: rect.minX, y: rect.midY - radius, width: rect.width, height: 2 * radius)
    let path = NSBezierPath(roundedRect: bar, xRadius: radius, yRadius: radius)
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
      let radius = 4 * zoom
      NSBezierPath(ovalIn: NSRect(x: knobRect.midX - radius, y: knobRect.midY - radius,
                                  width: 2 * radius, height: 2 * radius)).fill()
    }
  }
}

final class DesktopLyricsView: NSView {
  var action: ((String) -> Void)?
  var seek: ((Double) -> Void)?
  var resize: ((_ scale: CGFloat, _ topLeft: NSPoint?, _ finished: Bool) -> Void)?
  var contextMenu: (() -> NSMenu?)?
  private var dragStart: (point: NSPoint, topLeft: NSPoint, scale: CGFloat)?
  private var pinchScale: CGFloat?
  var resizing: Bool { dragStart != nil || pinchScale != nil }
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
  private let grip = NSImageView()
  private let progress = NSSlider()
  private let sliderCell = LyricProgressCell()
  private var buttons = [NSButton]()
  private var artwork: NSImage?
  var card: Bool { style.card }

  var baseSize: NSSize {
    let width: CGFloat = (card ? 560 : 760) * style.width
    let height = max(40, 1.52 * style.baseFontSize) + max(30, 0.84 * style.baseFontSize) +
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
    for view in [effect, tint, cover, main, second, toolbar, progress, grip] {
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
    grip.identifier = NSUserInterfaceItemIdentifier("resize")
    grip.imageScaling = .scaleNone
    grip.isHidden = true
    grip.layer?.shadowOpacity = 0.55
    grip.layer?.shadowOffset = .zero
    grip.layer?.shadowRadius = 2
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
    let scale = style.zoom
    style = LyricsStyle(values)
    style.zoom = scale
    setAccessibilityLabel(labels["title"])
    grip.toolTip = labels["sizeHint"]
    grip.setAccessibilityLabel(labels["size"])
    grip.contentTintColor = style.text.withAlphaComponent(0.85)
    refreshAppearance()
  }

  func setScale(_ value: CGFloat) {
    guard style.zoom != value else { return }
    style.zoom = value
    updateMetrics()
  }

  // Lay out at the final point size so Core Text and SF Symbols remain sharp.
  private func updateMetrics() {
    let zoom = style.zoom
    let radius = style.radius * zoom
    if #available(macOS 26, *), let glass = effect as? NSGlassEffectView {
      glass.cornerRadius = radius
    } else {
      effect.layer?.cornerRadius = radius
      effect.layer?.masksToBounds = true
    }
    tint.layer?.cornerRadius = radius
    cover.layer?.cornerRadius = style.coverRadius * zoom
    sliderCell.zoom = zoom
    if artwork == nil { setCover(nil) }
    toolbar.layer?.cornerRadius = 15 * zoom
    second.font = .systemFont(ofSize: max(12 * zoom, style.size * 0.55), weight: .medium)
    grip.image = NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right",
                         accessibilityDescription: labels["size"])?
      .withSymbolConfiguration(.init(pointSize: max(10, 11 * zoom), weight: .semibold))
    updateButtons()
    needsLayout = true
  }

  func refreshAppearance() {
    appearance = NSAppearance(named: style.dark ? .darkAqua : .aqua)
    updateMetrics()
    if #available(macOS 26, *), let glass = effect as? NSGlassEffectView {
      glass.tintColor = style.background.withAlphaComponent(0.18)
    }
    tint.layer?.borderColor = style.border.cgColor
    tint.layer?.borderWidth = 0.75
    cover.layer?.backgroundColor = style.text.withAlphaComponent(0.1).cgColor
    second.textColor = style.secondary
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
      .withSymbolConfiguration(.init(pointSize: 24 * style.zoom, weight: .medium))
    cover.contentTintColor = image == nil ? style.active : nil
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
    if !value { finishResize() }
    visible = value
    if !value { hover = false }
    refreshHover()
    syncTimer()
  }

  func setLocked(_ value: Bool) {
    if value { finishResize() }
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
        .withSymbolConfiguration(.init(pointSize: max(10, (i < 3 ? 14 : 12) * style.zoom), weight: .semibold))
      button.contentTintColor = style.text
    }
  }

  private func refreshHover() {
    let controls = (hover || resizing) && !locked && visible
    toolbar.isHidden = !controls
    if grip.isHidden == controls {
      grip.isHidden = !controls
      needsLayout = true
      window?.invalidateCursorRects(for: self)
    }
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
    let z = style.zoom
    let bottom: CGFloat = (style.progress ? 22 : 12) * z
    let contentHeight = max(0, bounds.height - bottom - 14 * z)
    let side = min(96 * z, contentHeight)
    cover.isHidden = !style.cover
    cover.frame = NSRect(x: 16 * z, y: bottom + (contentHeight - side) / 2, width: side, height: side)
    let start = style.cover ? side + 30 * z : 16 * z
    let width = max(0, bounds.width - start - 16 * z)
    let subHeight = max(30 * z, 0.84 * style.size)
    let center = !card && secondaryText.isEmpty && toolbar.isHidden
    main.frame = NSRect(x: start, y: center ? 0 : bottom + subHeight, width: width,
                        height: center ? bounds.height : max(0, bounds.height - bottom - subHeight - 10 * z))
    main.configure(text: primary, cues: cues, style: style)
    let padding = 10 * z
    let secondaryHeight = second.intrinsicContentSize.height
    second.frame = NSRect(x: start + main.gutter, y: bottom + (subHeight - secondaryHeight) / 2,
                          width: max(0, width - 2 * main.gutter), height: secondaryHeight)
    let gripSize = max(22, 24 * z)
    grip.frame = NSRect(x: bounds.width - gripSize - 3 * z, y: 3 * z, width: gripSize, height: gripSize)
    let toolbarHeight = 30 * z
    let buttonWidth = min(36 * z, max(0, width - padding - gripSize) / CGFloat(buttons.count))
    let toolbarWidth = CGFloat(buttons.count) * buttonWidth + padding
    toolbar.frame = NSRect(x: card ? start : (bounds.width - toolbarWidth) / 2,
                           y: bottom + (subHeight - toolbarHeight) / 2,
                           width: toolbarWidth, height: toolbarHeight)
    for (i, button) in buttons.enumerated() {
      button.frame = NSRect(x: padding / 2 + CGFloat(i) * buttonWidth, y: 0,
                            width: buttonWidth, height: toolbarHeight)
    }
    progress.isHidden = !style.progress
    let end = grip.isHidden ? bounds.width - 15 * z : grip.frame.minX - 4 * z
    progress.frame = NSRect(x: 15 * z, y: 2 * z, width: max(0, end - 15 * z), height: 18 * z)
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

  override func resetCursorRects() {
    super.resetCursorRects()
    guard !grip.isHidden, !locked else { return }
    if #available(macOS 15, *) {
      addCursorRect(grip.frame, cursor: .frameResize(position: .bottomRight, directions: .all))
    } else {
      addCursorRect(grip.frame, cursor: .crosshair)
    }
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    guard !locked, visible, let window = window else { return }
    guard !grip.isHidden, grip.frame.contains(convert(event.locationInWindow, from: nil)) else {
      return window.performDrag(with: event)
    }
    if event.clickCount == 2 {
      resize?(1, nil, true)
      return
    }
    let frame = window.frame
    dragStart = (window.convertPoint(toScreen: event.locationInWindow),
                 NSPoint(x: frame.minX, y: frame.maxY), style.zoom)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = dragStart, let window = window else { return }
    // The local coordinate space moves under the pointer. Project the
    // screen-space movement onto the diagonal of the original window.
    let point = window.convertPoint(toScreen: event.locationInWindow)
    let dx = point.x - start.point.x
    let dy = start.point.y - point.y
    let w = baseSize.width
    let h = baseSize.height
    let delta = (dx * w + dy * h) / (w * w + h * h)
    resize?(start.scale + delta, start.topLeft, false)
  }

  override func mouseUp(with event: NSEvent) {
    if dragStart != nil { finishResize() }
  }

  override func magnify(with event: NSEvent) {
    guard visible, !locked, dragStart == nil else { return }
    if event.phase == .cancelled || event.phase == .ended {
      finishResize()
      return
    }
    let next = DesktopLyrics.clampScale((pinchScale ?? style.zoom) + event.magnification)
    pinchScale = next
    resize?(next, nil, false)
    if event.phase.isEmpty { finishResize() }
  }

  func finishResize() {
    guard resizing else { return }
    let anchor = dragStart?.topLeft
    dragStart = nil
    pinchScale = nil
    resize?(style.zoom, anchor, true)
    refreshHover()
  }

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu?() }

  @objc private func buttonPressed(_ button: NSButton) {
    if let name = button.identifier?.rawValue { action?(name) }
  }

  @objc private func seekFromBar() { seek?(progress.doubleValue) }
}
