import AppKit

/// The day's-output capsule beside the pill, drawn by hand for the same reason
/// the pill is: it sits on screen all day and redrawing it should cost nothing.
///
/// Geometry and colour come from `OutputCapsule.layout`; this only paints.
@MainActor
final class OutputCapsuleView: NSView {

    private(set) var model: OutputCapsuleModel?
    private var layoutCache: OutputCapsule.Layout?

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Adopt a new model, or none. Returns whether the panel has to change
    /// size; a change of numbers alone only redraws.
    @discardableResult
    func retarget(_ new: OutputCapsuleModel?) -> Bool {
        guard new != model else { return false }
        let before = span
        if new?.scale != model?.scale { symbolCache.removeAll() }
        model = new
        layoutCache = new.map(OutputCapsule.layout)
        needsDisplay = true
        return span != before
    }

    var hasContent: Bool { layoutCache != nil }

    /// The capsule's own size; zero without a model.
    override var fittingSize: NSSize { layoutCache?.size ?? .zero }

    /// What the capsule adds to the panel: the gap and itself.
    var span: CGFloat {
        guard let model, let layoutCache else { return 0 }
        return OutputCapsule.Metrics(scale: model.scale).gap + layoutCache.size.width
    }

    var cornerRadius: CGFloat { layoutCache?.cornerRadius ?? 0 }

    /// The accessibility settings changed; baked glyphs are stale.
    func invalidateSymbols() {
        symbolCache.removeAll()
        layoutCache = model.map(OutputCapsule.layout)
        needsDisplay = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let layout = layoutCache else { return }
        // The capsule's own edge, as the pill strokes its own.
        let inset = layout.strokeWidth / 2
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset),
                                xRadius: max(0, layout.cornerRadius - inset),
                                yRadius: max(0, layout.cornerRadius - inset))
        edge.lineWidth = layout.strokeWidth
        HUDPalette.panelStroke.setStroke()
        edge.stroke()

        HUDPalette.rule.setFill()
        for rule in layout.rules {
            backingAlignedRect(rule, options: .alignAllEdgesNearest).fill()
        }

        for box in layout.squares {
            if let fill = box.style.fill {
                fill.nsColor.setFill()
                NSBezierPath(roundedRect: box.rect, xRadius: box.radius, yRadius: box.radius).fill()
            }
            if let stroke = box.style.stroke {
                // Inside the square, so an outline is exactly as big as a fill.
                let half = layout.squareStroke / 2
                let path = NSBezierPath(roundedRect: box.rect.insetBy(dx: half, dy: half),
                                        xRadius: max(0, box.radius - half),
                                        yRadius: max(0, box.radius - half))
                path.lineWidth = layout.squareStroke
                stroke.nsColor.setStroke()
                path.stroke()
            }
        }

        for icon in layout.icons {
            guard let image = symbol(icon.name, side: icon.bakedSide, color: icon.tint) else { continue }
            image.draw(in: backingAlignedRect(icon.rect, options: .alignAllEdgesNearest),
                       from: .zero, operation: .sourceOver, fraction: icon.opacity)
        }

        for text in layout.texts {
            HUDContentView.attributed(text.string, font: text.face.font(size: text.fontSize),
                                      tracking: text.tracking, color: text.color.nsColor)
                .draw(at: text.origin)
        }
    }

    // MARK: Symbols

    private struct SymbolKey: Hashable {
        let name: String
        let side: CGFloat
        let color: HUDColor
    }

    private var symbolCache: [SymbolKey: NSImage] = [:]

    /// Baked once per (name, size, colour), as the pill bakes its glyph.
    private func symbol(_ name: String, side: CGFloat, color: HUDColor) -> NSImage? {
        let key = SymbolKey(name: name, side: side, color: color)
        if let hit = symbolCache[key] { return hit }
        guard let vector = HUDIcons.vector(name) else { return nil }
        let fill = color.nsColor
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            vector.draw(in: rect)
            fill.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        image.isTemplate = false
        symbolCache[key] = image
        return image
    }

    // MARK: Accessibility

    override func isAccessibilityElement() -> Bool { false }
}
