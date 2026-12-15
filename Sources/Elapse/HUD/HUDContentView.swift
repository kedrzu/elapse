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
        var accent: HUDAccent = .session
        /// What every metric scales from — `Settings.fontSize`.
        var scale: CGFloat = 20

        /// Whether the *shape* differs, as opposed to only the colours. A change
        /// of accent or glyph redraws; a change of width resizes the window,
        /// which is far more expensive and much more visible.
        ///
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

    /// The pill at rest for the current model — where a transition is going.
    private var targetState: HUDRenderState = .empty
    /// What `draw(_:)` paints right now. Equal to `targetState` except between
    /// the `retarget` that armed a transition and the last frame of it.
    private var displayed: HUDRenderState = .empty
    /// Where the transition in flight started, and `nil` when none is.
    private var origin: HUDRenderState?

    /// Whether the last `retarget` moved `Settings.fontSize`. The caller reads
    /// it to refuse to animate: a size slider that lags behind its own thumb
    /// feels broken, and a scale change is the one case where the corner
    /// radius and every baked glyph move at once.
    private(set) var lastChangeMovedScale = false

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        canDrawSubviewsIntoLayer = true
        targetState = HUDContentView.renderState(for: model)
        displayed = targetState
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Adopt a new model.
    ///
    /// Returns whether the change is worth animating, which is exactly
    /// `metricsDiffer` — the same gate that used to decide whether to resize
    /// the window. `false` means the redraw this call has already scheduled is
    /// the whole job: the once-a-second tick, or a change of colour alone.
    ///
    /// `true` **arms** a transition and obliges the caller to drive it, either
    /// with `advance(to:)` every frame or with one `settle()`. Until one of
    /// those happens the pill still shows the previous state, deliberately: the
    /// first frame of an animation should be its beginning, not a flash of its
    /// end. Everything that is not pixels — `fittingSize`, the accessibility
    /// value, the menu header — reports the destination from this moment.
    @discardableResult
    func retarget(_ new: Model) -> Bool {
        guard new != model else { return false }
        let resized = new.metricsDiffer(from: model)
        lastChangeMovedScale = new.scale != model.scale
        if lastChangeMovedScale { symbolCache.removeAll() }
        model = new
        // `Layout` depends on the model only through scale, labels, `isPrimary`
        // and the *shape* of each value — which is precisely the set
        // `metricsDiffer` covers. So a tick keeps the cached frames and pays
        // for nothing but re-resolving its own strings and colours.
        if resized { cachedLayout = nil }
        targetState = HUDContentView.renderState(for: new, layout: currentLayout())

        guard resized else {
            origin = nil
            displayed = targetState
            needsDisplay = true
            return false
        }
        origin = displayed.pruned(keeping: targetState)
        return true
    }

    /// Place the pill at `t` along the armed transition, and report the size
    /// the window must have **this frame** — so the geometry and the drawing
    /// cannot disagree, which is the one failure mode this class is arranged
    /// around.
    @discardableResult
    func advance(to t: CGFloat) -> NSSize {
        guard let origin else { return displayed.size }
        displayed = HUDRenderState.interpolated(from: origin, to: targetState, t: t)
        needsDisplay = true
        return displayed.size
    }

    /// Jump to the end. Idempotent, and what every failure path calls.
    func settle() {
        origin = nil
        guard displayed != targetState else { return }
        displayed = targetState
        needsDisplay = true
    }

    /// Put an arbitrary state on screen, outside any model. `make hud-preview`
    /// draws interpolation frames that no snapshot corresponds to, and this is
    /// its way in.
    func adopt(_ state: HUDRenderState) {
        origin = nil
        targetState = state
        displayed = state
        needsDisplay = true
    }

    var isTransitioning: Bool { origin != nil }

    /// The size the pill has on screen this frame. Not the same question as
    /// `fittingSize`, which answers where it is *going* — mixing the two up
    /// either snaps the pill or strands the window at a half-finished width.
    var currentSize: NSSize { displayed.size }

    /// The radius the window host has to clip to this frame.
    var currentCornerRadius: CGFloat { displayed.cornerRadius }

    /// The accessibility settings changed, so every baked glyph is the wrong
    /// colour and so is every colour already resolved into the render state.
    /// Cheaper and more honest than trying to predict which.
    func invalidateSymbols() {
        symbolCache.removeAll()
        cachedLayout = nil
        targetState = HUDContentView.renderState(for: model)
        origin = nil
        displayed = targetState
        needsDisplay = true
    }

    // MARK: Metrics

    /// Every measurement in the pill, derived from one number so the whole thing
    /// scales with one setting.
    ///
    /// The ratios come from the `Direction C2` sheet in `design.pen`, read at its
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
    /// * **The primary number never moves.** Its distance from the leading edge
    ///   of the window is the padding, the tile and one gap — none of which
    ///   depend on how many context columns happen to be present. The pill is
    ///   laid out the same way in every corner of the screen; a pill anchored to
    ///   the right edge is pinned there by its frame, not by its contents.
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

        // The tile's side of the pill gets the tighter padding: it brings its
        // own visual weight, so the text side needs more air to balance it.
        // With no tile there is no weight to balance, so both sides get the
        // content padding and the work pill is evenly inset.
        let leadPad = hasTile ? m.padTile : m.padContent
        let trailPad = m.padContent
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

        // Visual order, left to right: the tile, then the columns with a rule
        // between each pair.
        enum Slot { case tile, column(Int), rule }
        var slots: [Slot] = []
        if hasTile { slots.append(.tile) }
        for index in model.columns.indices {
            if index > 0 { slots.append(.rule) }
            slots.append(.column(index))
        }

        var tile = NSRect.zero
        var icon = NSRect.zero
        var columns = [ColumnFrame?](repeating: nil, count: model.columns.count)
        var rules: [NSRect] = []

        // Walked from the leading edge, so that edge's spacing is exact and the
        // rounding slack in the total width lands on the far side — the primary
        // number sits a fixed distance in and cannot drift as columns come and
        // go.
        var cursor = leadPad

        func take(_ span: CGFloat) -> CGFloat {
            let start = cursor
            cursor += span
            return start
        }

        for (position, slot) in slots.enumerated() {
            if position > 0 { cursor += m.gap }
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
                let font = valueFonts[index]
                let boxWidth = columnWidths[index]
                let box = take(boxWidth)

                // Both lines are flush with the column's leading edge, so the
                // left edge of the number that matters is the one that cannot
                // drift.
                columns[index] = ColumnFrame(
                    x: box,
                    width: boxWidth,
                    labelOrigin: NSPoint(x: box, y: labelBaseline + labelFont.descender),
                    valueOrigin: NSPoint(x: box, y: valueBaseline + font.descender))
            }
        }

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

    // MARK: Render state

    /// Layout and colour policy resolved together, with nothing left to decide
    /// at draw time.
    ///
    /// The only place `HUDContentView.layout` and `HUDPalette` meet, and the
    /// only thing the interpolator and the animation tests ever see. Keeping it
    /// pure is what lets `make hud-preview` render a mid-transition frame that
    /// no snapshot corresponds to.
    static func renderState(for model: Model) -> HUDRenderState {
        renderState(for: model, layout: layout(model))
    }

    /// The same thing with the frames handed in, for the caller that already
    /// has them and knows they are still good.
    static func renderState(for model: Model, layout: Layout) -> HUDRenderState {
        let m = Metrics(scale: model.scale)
        let accent = HUDPalette.accent(model.accent)

        var tile: HUDRenderState.Tile?
        if let name = model.symbol, !layout.tile.isEmpty {
            tile = HUDRenderState.Tile(
                rect: layout.tile,
                radius: m.tileRadius,
                fill: HUDColor(HUDPalette.tileBackground(model.accent)),
                opacity: 1,
                icons: [HUDRenderState.Icon(name: name, bakedSide: m.iconSide,
                                            tint: HUDColor(accent), rect: layout.icon,
                                            opacity: 1)])
        }

        let columns = zip(model.columns, layout.columns).map { column, frame in
            HUDRenderState.Column(
                id: column.label,
                label: HUDRenderState.Text(
                    string: column.label, origin: frame.labelOrigin,
                    fontSize: m.labelSize, face: .label, tracking: m.labelTracking,
                    color: HUDColor(column.isPrimary ? HUDPalette.primaryLabel(model.accent)
                                                     : HUDPalette.secondaryLabel)),
                value: HUDRenderState.Text(
                    string: column.value, origin: frame.valueOrigin,
                    fontSize: column.isPrimary ? m.primaryValueSize : m.secondaryValueSize,
                    face: .counter(medium: column.isPrimary), tracking: m.valueTracking,
                    color: HUDColor(column.isPrimary ? accent : HUDPalette.secondaryValue)),
                opacity: 1)
        }

        let ruleColor = HUDColor(HUDPalette.rule)
        return HUDRenderState(
            size: layout.size,
            cornerRadius: layout.cornerRadius,
            strokeWidth: layout.strokeWidth,
            stroke: HUDColor(HUDPalette.panelStroke),
            tile: tile,
            columns: columns,
            rules: layout.rules.map { HUDRenderState.Rule(rect: $0, color: ruleColor, opacity: 1) })
    }

    private var cachedLayout: Layout?

    private func currentLayout() -> Layout {
        if let cachedLayout { return cachedLayout }
        let fresh = HUDContentView.layout(model)
        cachedLayout = fresh
        return fresh
    }

    /// Where the pill is *going*, never where it is. A `resizeToFit` that read
    /// the interpolated size mid-flight would strand the window at a
    /// half-finished width; `currentSize` is the other question.
    override var fittingSize: NSSize { targetState.size }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        cachedLayout = nil
        needsDisplay = true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        paint(displayed)
    }

    /// One painter for the resting pill and for every frame of a transition.
    /// Two would be two chances for an animation to land somewhere its own
    /// endpoint does not.
    private func paint(_ state: HUDRenderState) {
        // The pill's own edge. Glass has no boundary of its own over a white
        // editor, and without this line the panel dissolves into it.
        //
        // Taken from `bounds` rather than from `state.size`: it has to hug the
        // window that actually exists, even on the one frame where a resize and
        // a repaint disagree.
        let inset = state.strokeWidth / 2
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset),
            xRadius: max(0, state.cornerRadius - inset),
            yRadius: max(0, state.cornerRadius - inset))
        edge.lineWidth = state.strokeWidth
        state.stroke.nsColor.setStroke()
        edge.stroke()

        if let tile = state.tile, tile.opacity > 0 {
            tile.fill.fading(to: tile.opacity).nsColor.setFill()
            NSBezierPath(roundedRect: backingAlignedRect(tile.rect, options: .alignAllEdgesNearest),
                         xRadius: tile.radius, yRadius: tile.radius).fill()

            for icon in tile.icons where icon.opacity > 0 {
                // Lucide draws every glyph on the same 24pt square, so the
                // icon box *is* the glyph's box — no fitting, no optical
                // second-guessing, and a wide mark like `pause` cannot end up
                // towering over a tall one like `hourglass`.
                //
                // Half a point of offset makes a 25pt glyph visibly soft on a
                // 2x display, and this is a mark the user stares at for hours.
                guard let image = symbol(icon.name, side: icon.bakedSide, color: icon.tint)
                else { continue }
                image.draw(in: backingAlignedRect(icon.rect, options: .alignAllEdgesNearest),
                           from: .zero, operation: .sourceOver,
                           fraction: icon.opacity * tile.opacity)
            }
        }

        for rule in state.rules where rule.opacity > 0 {
            rule.color.fading(to: rule.opacity).nsColor.setFill()
            backingAlignedRect(rule.rect, options: .alignAllEdgesNearest).fill()
        }

        for column in state.columns where column.opacity > 0 {
            paint(column.label, opacity: column.opacity)
            paint(column.value, opacity: column.opacity)
        }
    }

    private func paint(_ text: HUDRenderState.Text, opacity: CGFloat) {
        HUDContentView.attributed(text.string,
                                  font: text.face.font(size: text.fontSize),
                                  tracking: text.tracking,
                                  color: text.color.fading(to: opacity).nsColor)
            .draw(at: text.origin)
    }

    // MARK: Symbols

    /// Keyed by `HUDColor` rather than `NSColor`: two `NSColor`s naming the
    /// same amber hash differently if they came from different colour spaces,
    /// and a cache that misses on every lookup is worse than no cache.
    private struct SymbolKey: Hashable {
        let name: String
        let side: CGFloat
        let color: HUDColor
    }

    private var symbolCache: [SymbolKey: NSImage] = [:]

    private func symbol(_ name: String, side: CGFloat, color: HUDColor) -> NSImage? {
        let key = SymbolKey(name: name, side: side, color: color)
        if let hit = symbolCache[key] { return hit }
        guard let vector = HUDIcons.vector(name) else { return nil }

        // Baked once per (name, size, colour), at the size it will be drawn:
        // the source is vector, so this is a clean rasterisation rather than a
        // scaled bitmap, and re-tinting it sixty times a minute is exactly the
        // cost this class exists to refuse.
        let box = NSSize(width: side, height: side)
        let fill = color.nsColor
        let tinted = NSImage(size: box, flipped: false) { rect in
            vector.draw(in: rect)
            fill.set()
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
