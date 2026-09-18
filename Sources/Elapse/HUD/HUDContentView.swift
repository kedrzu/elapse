import AppKit

/// The pill's contents: a stack of rows, each a glyph and a number, drawn by hand.
///
/// One custom view with one `draw(_:)` rather than a stack of `NSTextField`s or
/// a SwiftUI hosting view. Setting a text field's `stringValue` invalidates its
/// intrinsic content size and triggers a layout pass; SwiftUI re-evaluates a
/// body and runs a diff. Both are trivial once — but this runs every second for
/// twelve hours a day, and drawing a few strings costs neither.
///
/// The glyphs are held to the same standard: an SF Symbol is rasterised once per
/// (name, size, weight, colour) and cached. Tinting one on every frame would
/// quietly undo the entire reason this class draws by hand.
@MainActor
final class HUDContentView: NSView {

    // MARK: Model

    struct Row: Equatable {
        /// SF Symbol name. `nil` draws a text-only row; a name that does not
        /// resolve degrades to the same thing rather than crashing.
        var symbol: String?
        var text: String
        /// A word set after the number in a smaller, dimmer face — "today",
        /// "break". This, and not the digits, is what stops a readout looking
        /// like machine output.
        var caption: String?
        var fontSize: CGFloat
        var weight: NSFont.Weight
        var tone: RowTone
        /// Draws the row on a rounded backing of its own.
        var chip: Bool = false
        /// What VoiceOver reads for this row.
        var accessibility: String
    }

    struct Model: Equatable {
        var rows: [Row] = []
        /// A hairline drawn under this row index.
        var separatorAfter: Int?
        /// What every metric scales from — `Settings.fontSize`.
        var scale: CGFloat = 26
        /// What the glass behind the rows is coloured with, if anything.
        var tint: NSColor?

        /// Whether the *shape* differs, as opposed to only the colours. A change
        /// of tone or glyph redraws; a change of length resizes the window,
        /// which is far more expensive and much more visible.
        func metricsDiffer(from other: Model) -> Bool {
            if scale != other.scale || separatorAfter != other.separatorAfter { return true }
            if rows.count != other.rows.count { return true }
            return zip(rows, other.rows).contains { a, b in
                a.text.count != b.text.count
                    || a.caption?.count != b.caption?.count
                    || a.fontSize != b.fontSize
                    || a.weight != b.weight
                    || (a.symbol == nil) != (b.symbol == nil)
                    || a.chip != b.chip
            }
        }
    }

    private(set) var model = Model()

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        canDrawSubviewsIntoLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Redraws only when the rendered result would actually differ. Above an
    /// hour the session string changes once a minute, so most ticks do nothing.
    /// Returns whether the pill needs resizing.
    @discardableResult
    func update(_ new: Model) -> Bool {
        guard new != model else { return false }
        let resized = new.metricsDiffer(from: model)
        if new.scale != model.scale { symbolCache.removeAll() }
        model = new
        cachedLayout = nil
        needsDisplay = true
        return resized
    }

    /// The accessibility settings changed, so every baked glyph is the wrong
    /// colour. Cheaper and more honest than trying to predict which.
    func invalidateSymbols() {
        symbolCache.removeAll()
        cachedLayout = nil
        needsDisplay = true
    }

    // MARK: Metrics

    /// Every measurement in the pill, derived from one number so the whole thing
    /// scales with one setting.
    struct Metrics {
        let horizontalPadding, verticalPadding: CGFloat
        let lineGap, glyphGap, captionGap: CGFloat
        let separatorGap, separatorInset: CGFloat
        let chipPaddingX, chipPaddingY: CGFloat
        let hairline: CGFloat

        init(scale: CGFloat, hairline: CGFloat) {
            horizontalPadding = (scale * 0.78).rounded()
            verticalPadding = (scale * 0.40).rounded()
            lineGap = (scale * 0.10).rounded()
            glyphGap = (scale * 0.22).rounded()
            captionGap = (scale * 0.16).rounded()
            separatorGap = (scale * 0.20).rounded()
            separatorInset = (scale * 0.30).rounded()
            chipPaddingX = (scale * 0.26).rounded()
            chipPaddingY = (scale * 0.10).rounded()
            self.hairline = hairline
        }
    }

    struct RowFrame: Equatable {
        var glyph: NSRect?
        /// Lower-left of the line fragment, which is where `draw(at:)` wants it.
        var textOrigin: NSPoint
        var captionOrigin: NSPoint?
        var chip: NSRect?
    }

    struct Layout: Equatable {
        var size: NSSize
        var frames: [RowFrame]
        var separator: NSRect?
    }

    static func font(for row: Row) -> NSFont {
        // Tabular figures are non-negotiable: a ticking clock whose digits
        // change width is unusable in peripheral vision.
        .monospacedDigitSystemFont(ofSize: row.fontSize, weight: row.weight)
    }

    static func captionFont(for row: Row) -> NSFont {
        .systemFont(ofSize: max(9, (row.fontSize * 0.48).rounded()), weight: .medium)
    }

    private static func glyphSide(_ font: NSFont) -> CGFloat { (font.pointSize * 0.86).rounded() }

    private static func lineHeight(_ font: NSFont) -> CGFloat { font.ascender - font.descender }

    private static func width(_ text: String, _ font: NSFont) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    /// The width of the slot a value is laid out in: as wide as the widest value
    /// of the same shape. With tabular figures that slot cannot change width as
    /// the digits roll over, so the pill never breathes.
    private static func slotWidth(_ text: String, _ font: NSFont) -> CGFloat {
        width(TimeFormatter.widthTemplate(for: text), font)
    }

    /// Every frame in the pill, as a pure function of the model.
    ///
    /// Extracted from `draw(_:)` and `fittingSize` rather than duplicated across
    /// them: the one failure mode of a hand-drawn view is a size that disagrees
    /// with what gets drawn into it, and two copies of this arithmetic is how
    /// that happens. It is also the only part of this class a test can reach.
    static func layout(_ model: Model, hairline: CGFloat = 0.5) -> Layout {
        let m = Metrics(scale: model.scale, hairline: hairline)
        let fonts = model.rows.map { font(for: $0) }

        // One fixed glyph column for the whole pill, so swapping an hourglass
        // for a walking figure — glyphs of quite different advance — cannot
        // change the width of the window.
        let glyphColumn: CGFloat = zip(model.rows, fonts)
            .filter { $0.0.symbol != nil }
            .map { glyphSide($0.1) + m.glyphGap }
            .max() ?? 0

        // Pass one: how wide is the widest row, and how tall is each.
        var groupWidths: [CGFloat] = []
        var rowHeights: [CGFloat] = []
        var widest: CGFloat = 0
        for (row, font) in zip(model.rows, fonts) {
            var group = glyphColumn + slotWidth(row.text, font)
            if let caption = row.caption {
                group += m.captionGap + width(caption, captionFont(for: row))
            }
            groupWidths.append(group)
            rowHeights.append(lineHeight(font) + (row.chip ? m.chipPaddingY * 2 : 0))
            widest = max(widest, group + (row.chip ? m.chipPaddingX * 2 : 0))
        }

        var height = m.verticalPadding * 2 + rowHeights.reduce(0, +)
        for index in model.rows.indices.dropLast() {
            height += model.separatorAfter == index ? m.separatorGap * 2 + m.hairline : m.lineGap
        }

        let size = NSSize(width: (widest + m.horizontalPadding * 2).rounded(), height: height.rounded())

        // Pass two: place everything, top down, in a bottom-left coordinate space.
        var frames: [RowFrame] = []
        var separator: NSRect?
        var top = size.height - m.verticalPadding

        for (index, row) in model.rows.enumerated() {
            let font = fonts[index]
            let bottom = top - rowHeights[index]
            // The group is centred as a whole, so the composition reads centred
            // while each value still sits in its own unchanging slot.
            let groupX = ((size.width - groupWidths[index]) / 2).rounded()
            let textBottom = bottom + (row.chip ? m.chipPaddingY : 0)

            var glyph: NSRect?
            if row.symbol != nil {
                let side = glyphSide(font)
                let baseline = textBottom - font.descender
                // Cap-height centring, not line-box centring: the descender
                // would pull the box down and leave the glyph floating high.
                glyph = NSRect(x: groupX, y: baseline + font.capHeight / 2 - side / 2,
                               width: side, height: side)
            }

            let slotX = groupX + glyphColumn
            let slot = slotWidth(row.text, font)
            let textX = slotX + ((slot - width(row.text, font)) / 2)

            var captionOrigin: NSPoint?
            if row.caption != nil {
                let caption = captionFont(for: row)
                // Sat on the number's baseline, not centred on its box, so the
                // word looks written alongside the digits rather than beside them.
                let baseline = textBottom - font.descender
                captionOrigin = NSPoint(x: slotX + slot + m.captionGap, y: baseline + caption.descender)
            }

            frames.append(RowFrame(
                glyph: glyph,
                textOrigin: NSPoint(x: textX, y: textBottom),
                captionOrigin: captionOrigin,
                chip: row.chip ? NSRect(x: groupX - m.chipPaddingX, y: bottom,
                                        width: groupWidths[index] + m.chipPaddingX * 2,
                                        height: rowHeights[index]) : nil))

            if index < model.rows.count - 1 {
                if model.separatorAfter == index {
                    let inset = m.horizontalPadding + m.separatorInset
                    separator = NSRect(x: inset, y: bottom - m.separatorGap - m.hairline,
                                       width: max(0, size.width - inset * 2), height: m.hairline)
                    top = bottom - m.separatorGap * 2 - m.hairline
                } else {
                    top = bottom - m.lineGap
                }
            }
        }

        return Layout(size: size, frames: frames, separator: separator)
    }

    private var cachedLayout: Layout?
    private var cachedHairline: CGFloat = 0.5

    private var hairline: CGFloat { 1 / (window?.backingScaleFactor ?? 2) }

    private func currentLayout() -> Layout {
        let scale = hairline
        if let cachedLayout, cachedHairline == scale { return cachedLayout }
        let fresh = HUDContentView.layout(model, hairline: scale)
        cachedLayout = fresh
        cachedHairline = scale
        return fresh
    }

    override var fittingSize: NSSize { currentLayout().size }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        cachedLayout = nil
        needsDisplay = true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let layout = currentLayout()

        if let rect = layout.separator {
            HUDPalette.separator.setFill()
            rect.fill()
        }

        for (row, frame) in zip(model.rows, layout.frames) {
            let color = HUDPalette.text(for: row.tone)
            let font = HUDContentView.font(for: row)

            if let chip = frame.chip {
                HUDPalette.chipBackground.setFill()
                NSBezierPath(roundedRect: chip,
                             xRadius: chip.height / 2, yRadius: chip.height / 2).fill()
            }

            if let name = row.symbol, let rect = frame.glyph,
               let image = symbol(name, font: font, color: color) {
                // Half a point of offset makes a 26pt symbol visibly soft on a
                // 2x display, and this is a glyph the user stares at for hours.
                image.draw(in: backingAlignedRect(rect, options: .alignAllEdgesNearest))
            }

            NSAttributedString(string: row.text, attributes: [.font: font, .foregroundColor: color])
                .draw(at: frame.textOrigin)

            if let caption = row.caption, let origin = frame.captionOrigin {
                NSAttributedString(string: caption, attributes: [
                    .font: HUDContentView.captionFont(for: row),
                    .foregroundColor: color.withAlphaComponent(color.alphaComponent * 0.7),
                ]).draw(at: origin)
            }
        }
    }

    // MARK: Symbols

    private struct SymbolKey: Hashable {
        let name: String
        let points: CGFloat
        let weight: CGFloat
        let color: NSColor
    }

    private var symbolCache: [SymbolKey: NSImage] = [:]

    private func symbol(_ name: String, font: NSFont, color: NSColor) -> NSImage? {
        let key = SymbolKey(name: name, points: font.pointSize,
                            weight: NSFontDescriptor.SymbolicTraits.symbolWeight(of: font),
                            color: color)
        if let hit = symbolCache[key] { return hit }

        // `pointSize:weight:scale:` matched to the row's own font rather than a
        // text style: text styles track the system font size, which this pill
        // deliberately does not — it scales from one setting. 0.86 of the point
        // size lands the glyph's cap height on the digits' cap height.
        let config = NSImage.SymbolConfiguration(pointSize: font.pointSize * 0.86,
                                                 weight: .medium, scale: .medium)
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let mask = base.withSymbolConfiguration(config) else { return nil }

        // Baked once per (name, size, weight, colour). A template `NSImage`
        // tints itself only inside an `NSImageView` or a button cell; drawn by
        // hand it comes out black, and re-tinting it sixty times a minute is
        // exactly the cost this class exists to refuse.
        let tinted = NSImage(size: mask.size, flipped: false) { rect in
            mask.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        symbolCache[key] = tinted
        return tinted
    }

    // MARK: Accessibility
    //
    // Hand-rolled, because drawing by hand means VoiceOver gets nothing for free.

    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }

    override func accessibilityLabel() -> String? { "Elapse" }

    override func accessibilityValue() -> Any? {
        model.rows.map(\.accessibility).joined(separator: ", ")
    }
}

private extension NSFontDescriptor.SymbolicTraits {
    /// The weight axis as a plain number, for use as a cache key.
    static func symbolWeight(of font: NSFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
        return traits?[.weight] as? CGFloat ?? 0
    }
}
