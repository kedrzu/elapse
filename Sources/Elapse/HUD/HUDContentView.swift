import AppKit

/// The pill's contents: a status tile and a row of labelled numbers, drawn by hand.
///
/// One custom view with one `draw(_:)` rather than a stack of `NSTextField`s or
/// a SwiftUI hosting view. Setting a text field's `stringValue` invalidates its
/// intrinsic content size and triggers a layout pass; SwiftUI re-evaluates a
/// body and runs a diff. Both are trivial once — but this runs every second for
/// twelve hours a day, and drawing a few strings costs neither.
///
/// The glyph is held to the same standard: an SF Symbol is rasterised once per
/// (name, size, weight, colour) and cached. Tinting one on every frame would
/// quietly undo the entire reason this class draws by hand.
@MainActor
final class HUDContentView: NSView {

    // MARK: Model

    /// One labelled number. The label is not decoration — it is what lets three
    /// numbers sit side by side without the reader having to work out which is
    /// which from their format alone.
    struct Column: Equatable {
        var label: String
        var value: String
        /// The live number this pill exists to show. Exactly one column is
        /// primary; it is larger, it wears the state's colour, and it is the one
        /// anchored to a fixed point on screen.
        var isPrimary: Bool
        /// What VoiceOver reads for this column.
        var accessibility: String
    }

    struct Model: Equatable {
        /// Lucide icon name for the status tile. `nil` drops the tile; a name
        /// that does not resolve degrades to an empty tile rather than crashing.
        var symbol: String?
        var columns: [Column] = []
        var accent: HUDAccent = .calm
        /// What every metric scales from — `Settings.fontSize`.
        var scale: CGFloat = 20
        /// Tile on the trailing edge and columns running right to left, for a
        /// pill anchored to the screen's right edge. See `layout`.
        var mirrored: Bool = false

        /// Whether the *shape* differs, as opposed to only the colours. A change
        /// of accent or glyph redraws; a change of width resizes the window,
        /// which is far more expensive and much more visible.
        ///
        /// Mirroring is deliberately absent: it rearranges the pill without
        /// changing its size, so the window must stay exactly where it is.
        func metricsDiffer(from other: Model) -> Bool {
            if scale != other.scale { return true }
            if (symbol == nil) != (other.symbol == nil) { return true }
            if columns.count != other.columns.count { return true }
            return zip(columns, other.columns).contains { a, b in
                a.label != b.label
                    || a.isPrimary != b.isPrimary
                    // Not the value, its shape: `52:13` and `48:00` occupy the
                    // same slot, so a ticking clock must not resize anything.
                    || TimeFormatter.widthTemplate(for: a.value)
                        != TimeFormatter.widthTemplate(for: b.value)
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
    ///
    /// The ratios come from the `Kierunek C2` sheet in `design.pen`, read at its
    /// drawn size of 20: a 65pt band, a 40pt tile, a 20pt counter. Keeping them
    /// as ratios rather than constants is what lets the size slider run from 12
    /// to 28 without a second set of numbers.
    struct Metrics {
        let scale: CGFloat
        /// Asymmetric on purpose: the tile brings its own visual weight to its
        /// side, so the text side needs more air to balance it.
        let padTile, padContent, padTop, padBottom: CGFloat
        let tileSide, tileRadius, iconSide: CGFloat
        /// One gap between every pair of elements — tile, column, rule, column.
        let gap: CGFloat
        /// Between a column's label and its number.
        let stackGap: CGFloat
        let ruleWidth, ruleHeight: CGFloat
        let cornerRadius, strokeWidth: CGFloat
        let primaryValueSize, secondaryValueSize, labelSize: CGFloat
        let valueTracking, labelTracking: CGFloat

        init(scale: CGFloat) {
            self.scale = scale
            padTile = scale * 0.70
            padContent = scale * 0.90
            padTop = scale * 0.60
            padBottom = scale * 0.65
            tileSide = scale * 2.00
            tileRadius = scale * 0.60
            iconSide = scale * 1.25
            gap = scale * 0.70
            stackGap = scale * 0.25
            ruleWidth = 1
            ruleHeight = scale * 1.50
            cornerRadius = scale * 0.70
            strokeWidth = 1
            primaryValueSize = scale
            secondaryValueSize = scale * 0.65
            labelSize = scale * 0.425
            valueTracking = scale * -0.025
            labelTracking = scale * 0.045
        }

        /// The band is exactly as tall as the tile plus its padding, in every
        /// state. A HUD whose height moves makes the eye re-find the number on
        /// every transition, which is the single loudest thing a passive readout
        /// can do.
        var height: CGFloat { (padTop + tileSide + padBottom).rounded() }

        func valueFont(primary: Bool) -> NSFont {
            HUDFonts.value(size: primary ? primaryValueSize : secondaryValueSize,
                           weight: primary ? .medium : .regular)
        }

        var labelFont: NSFont { HUDFonts.label(size: labelSize) }
    }

    struct ColumnFrame: Equatable {
        /// Left edge of the column box, whichever edge its text is aligned to.
        var x: CGFloat
        var width: CGFloat
        /// Lower-left of the line fragment, which is where `draw(at:)` wants it.
        var labelOrigin: NSPoint
        var valueOrigin: NSPoint
    }

    struct Layout: Equatable {
        var size: NSSize
        /// `.zero` when the model carries no symbol.
        var tile: NSRect
        var icon: NSRect
        var columns: [ColumnFrame]
        var rules: [NSRect]
        var cornerRadius: CGFloat
        var strokeWidth: CGFloat
    }

    // MARK: Text

    /// One builder for measuring and for drawing, because a pill whose measured
    /// width disagrees with its drawn width is the one bug this whole file is
    /// arranged to prevent.
    ///
    /// Tracking is applied to every character but the last: `kern` after the
    /// final glyph is trailing air that widens the measured box and pushes
    /// right-aligned text off its anchor.
    static func attributed(_ text: String, font: NSFont,
                           tracking: CGFloat, color: NSColor) -> NSAttributedString {
        let string = NSMutableAttributedString(
            string: text, attributes: [.font: font, .foregroundColor: color])
        let length = (text as NSString).length
        if tracking != 0, length > 1 {
            string.addAttribute(.kern, value: tracking, range: NSRange(location: 0, length: length - 1))
        }
        return string
    }

    private static func width(_ text: String, font: NSFont, tracking: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        return attributed(text, font: font, tracking: tracking, color: .white).size().width
    }

    /// The width of the slot a value is laid out in: as wide as the widest value
    /// of the same shape. With a monospaced face that slot cannot change width
    /// as the digits roll over, so the pill never breathes.
    private static func slotWidth(_ text: String, font: NSFont, tracking: CGFloat) -> CGFloat {
        width(TimeFormatter.widthTemplate(for: text), font: font, tracking: tracking)
    }

    // MARK: Layout

    /// Every frame in the pill, as a pure function of the model.
    ///
    /// Extracted from `draw(_:)` and `fittingSize` rather than duplicated across
    /// them: the one failure mode of a hand-drawn view is a size that disagrees
    /// with what gets drawn into it, and two copies of this arithmetic is how
    /// that happens. It is also the only part of this class a test can reach.
    ///
    /// Two properties this has to hold, and which the tests pin down:
    ///
    /// * **The height never moves.** It comes from the tile, not the content.
    /// * **The primary number never moves.** Its distance from the anchored edge
    ///   of the window is the padding, the tile and one gap — none of which
    ///   depend on how many context columns happen to be present. Mirroring is
    ///   what extends that to a pill living in a right-hand corner: the window
    ///   is pinned by its right edge there, so the tile goes to the right edge
    ///   and the columns read inward from it.
    static func layout(_ model: Model) -> Layout {
        let m = Metrics(scale: model.scale)
        let labelFont = m.labelFont
        let valueFonts = model.columns.map { m.valueFont(primary: $0.isPrimary) }

        // Widths first. A column is as wide as the wider of its two lines.
        let columnWidths: [CGFloat] = zip(model.columns, valueFonts).map { column, font in
            max(width(column.label, font: labelFont, tracking: m.labelTracking),
                slotWidth(column.value, font: font, tracking: m.valueTracking))
        }

        let hasTile = model.symbol != nil
        let ruleCount = max(0, model.columns.count - 1)
        var content = columnWidths.reduce(0, +)
            + CGFloat(ruleCount) * (m.ruleWidth + m.gap * 2)
        if hasTile { content += m.tileSide + m.gap }

        // The tile's side of the pill gets the tighter padding, and that
        // asymmetry mirrors along with everything else.
        let leadPad = model.mirrored ? m.padContent : m.padTile
        let trailPad = model.mirrored ? m.padTile : m.padContent
        let size = NSSize(width: (leadPad + content + trailPad).rounded(), height: m.height)

        // Both lines of every column sit on two shared baselines, so the row
        // reads as one sentence rather than three cards that happen to be
        // adjacent. Everything centres on the padded content box, not on the
        // panel: the vertical padding is deliberately uneven — 12 over, 13
        // under — because an optically centred band needs slightly more room
        // below it than above.
        let valueCap = valueFonts.map(\.capHeight).max() ?? 0
        let labelCap = labelFont.capHeight
        let centreY = m.padBottom + (m.height - m.padTop - m.padBottom) / 2
        let blockHeight = labelCap + m.stackGap + valueCap
        let valueBaseline = centreY - blockHeight / 2
        let labelBaseline = valueBaseline + valueCap + m.stackGap

        // Visual order, left to right. Mirroring reverses the columns and moves
        // the tile to the far side; nothing else in this function knows about it.
        enum Slot { case tile, column(Int), rule }
        var slots: [Slot] = []
        let indices = Array(model.columns.indices)
        if model.mirrored {
            for index in indices.reversed() {
                slots.append(.column(index))
                if index > 0 { slots.append(.rule) }
            }
            if hasTile { slots.append(.tile) }
        } else {
            if hasTile { slots.append(.tile) }
            for index in indices {
                if index > 0 { slots.append(.rule) }
                slots.append(.column(index))
            }
        }

        var tile = NSRect.zero
        var icon = NSRect.zero
        var columns = [ColumnFrame?](repeating: nil, count: model.columns.count)
        var rules: [NSRect] = []

        // Walked from the edge the window is pinned by, so that edge's spacing
        // is exact and the rounding slack in the total width lands on the far
        // side. Anchoring the primary number is the whole point of mirroring,
        // and accumulating from the wrong end would leave it drifting by a
        // fraction of a point every time a column came or went.
        let order = model.mirrored ? Array(slots.reversed()) : slots
        var cursor = model.mirrored ? size.width - trailPad : leadPad

        func take(_ span: CGFloat) -> CGFloat {
            if model.mirrored {
                cursor -= span
                return cursor
            }
            let start = cursor
            cursor += span
            return start
        }

        for (position, slot) in order.enumerated() {
            if position > 0 { cursor += model.mirrored ? -m.gap : m.gap }
            switch slot {
            case .tile:
                tile = NSRect(x: take(m.tileSide), y: centreY - m.tileSide / 2,
                              width: m.tileSide, height: m.tileSide)
                icon = NSRect(x: tile.midX - m.iconSide / 2, y: tile.midY - m.iconSide / 2,
                              width: m.iconSide, height: m.iconSide)
            case .rule:
                rules.append(NSRect(x: take(m.ruleWidth), y: centreY - m.ruleHeight / 2,
                                    width: m.ruleWidth, height: m.ruleHeight))
            case .column(let index):
                let column = model.columns[index]
                let font = valueFonts[index]
                let boxWidth = columnWidths[index]
                let box = take(boxWidth)

                // Aligned to the edge the window is anchored by, so the edge of
                // the number that matters is the one that cannot drift.
                let labelWidth = width(column.label, font: labelFont, tracking: m.labelTracking)
                let valueWidth = width(column.value, font: font, tracking: m.valueTracking)

                columns[index] = ColumnFrame(
                    x: box,
                    width: boxWidth,
                    labelOrigin: NSPoint(x: model.mirrored ? box + boxWidth - labelWidth : box,
                                         y: labelBaseline + labelFont.descender),
                    valueOrigin: NSPoint(x: model.mirrored ? box + boxWidth - valueWidth : box,
                                         y: valueBaseline + font.descender))
            }
        }

        // Rules come out back to front when the walk does.
        if model.mirrored { rules.reverse() }

        return Layout(size: size,
                      tile: tile,
                      icon: icon,
                      columns: columns.compactMap { $0 },
                      rules: rules,
                      cornerRadius: min(m.cornerRadius, size.height / 2, size.width / 2),
                      strokeWidth: m.strokeWidth)
    }

    /// The pill's corner radius, for the window host and the preview tool. One
    /// definition, because three copies of it is how a rounded rect ends up
    /// clipping a differently rounded rect.
    static func cornerRadius(scale: CGFloat, size: NSSize) -> CGFloat {
        min(Metrics(scale: scale).cornerRadius, size.height / 2, size.width / 2)
    }

    private var cachedLayout: Layout?

    private func currentLayout() -> Layout {
        if let cachedLayout { return cachedLayout }
        let fresh = HUDContentView.layout(model)
        cachedLayout = fresh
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
        let m = Metrics(scale: model.scale)
        let accent = HUDPalette.accent(model.accent)

        // The pill's own edge. Glass has no boundary of its own over a white
        // editor, and without this line the panel dissolves into it.
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: layout.strokeWidth / 2, dy: layout.strokeWidth / 2),
            xRadius: max(0, layout.cornerRadius - layout.strokeWidth / 2),
            yRadius: max(0, layout.cornerRadius - layout.strokeWidth / 2))
        edge.lineWidth = layout.strokeWidth
        HUDPalette.panelStroke.setStroke()
        edge.stroke()

        if let name = model.symbol, !layout.tile.isEmpty {
            HUDPalette.tileBackground(model.accent).setFill()
            NSBezierPath(roundedRect: backingAlignedRect(layout.tile, options: .alignAllEdgesNearest),
                         xRadius: m.tileRadius, yRadius: m.tileRadius).fill()

            if let image = symbol(name, side: m.iconSide, color: accent) {
                // Lucide draws every glyph on the same 24pt square, so the
                // icon box *is* the glyph's box — no fitting, no optical
                // second-guessing, and a wide mark like `pause` cannot end up
                // towering over a tall one like `hourglass`.
                //
                // Half a point of offset makes a 25pt glyph visibly soft on a
                // 2x display, and this is a mark the user stares at for hours.
                image.draw(in: backingAlignedRect(layout.icon, options: .alignAllEdgesNearest))
            }
        }

        HUDPalette.rule.setFill()
        for rule in layout.rules {
            backingAlignedRect(rule, options: .alignAllEdgesNearest).fill()
        }

        let labelFont = m.labelFont
        for (column, frame) in zip(model.columns, layout.columns) {
            let labelColor = column.isPrimary
                ? HUDPalette.primaryLabel(model.accent) : HUDPalette.secondaryLabel
            let valueColor = column.isPrimary ? accent : HUDPalette.secondaryValue

            HUDContentView.attributed(column.label, font: labelFont,
                                      tracking: m.labelTracking, color: labelColor)
                .draw(at: frame.labelOrigin)

            HUDContentView.attributed(column.value, font: m.valueFont(primary: column.isPrimary),
                                      tracking: m.valueTracking, color: valueColor)
                .draw(at: frame.valueOrigin)
        }
    }

    // MARK: Symbols

    private struct SymbolKey: Hashable {
        let name: String
        let side: CGFloat
        let color: NSColor
    }

    private var symbolCache: [SymbolKey: NSImage] = [:]

    private func symbol(_ name: String, side: CGFloat, color: NSColor) -> NSImage? {
        let key = SymbolKey(name: name, side: side, color: color)
        if let hit = symbolCache[key] { return hit }
        guard let vector = HUDIcons.vector(name) else { return nil }

        // Baked once per (name, size, colour), at the size it will be drawn:
        // the source is vector, so this is a clean rasterisation rather than a
        // scaled bitmap, and re-tinting it sixty times a minute is exactly the
        // cost this class exists to refuse.
        let box = NSSize(width: side, height: side)
        let tinted = NSImage(size: box, flipped: false) { rect in
            vector.draw(in: rect)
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
        model.columns.map(\.accessibility).joined(separator: ", ")
    }
}
