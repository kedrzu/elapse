import AppKit

/// The pill's contents: two numbers and a dot, drawn by hand.
///
/// One custom view with one `draw(_:)` rather than a stack of `NSTextField`s or
/// a SwiftUI hosting view. Setting a text field's `stringValue` invalidates its
/// intrinsic content size and triggers a layout pass; SwiftUI re-evaluates a
/// body and runs a diff. Both are trivial once — but this runs every second for
/// twelve hours a day, and drawing two strings costs neither.
@MainActor
final class HUDContentView: NSView {

    struct Model: Equatable {
        var session: String = "0:00"
        var today: String?
        var fontSize: CGFloat = 15
        var weight: NSFont.Weight = .medium
    }

    private(set) var model = Model()

    // Layout is derived from the session font size so the whole pill scales
    // with one setting.
    private var horizontalPadding: CGFloat { (model.fontSize * 0.78).rounded() }
    private var verticalPadding: CGFloat { (model.fontSize * 0.40).rounded() }
    private var lineGap: CGFloat { (model.fontSize * 0.08).rounded() }
    private var todayFontSize: CGFloat { max(10, (model.fontSize * 0.60).rounded()) }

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
    @discardableResult
    func update(_ new: Model) -> Bool {
        guard new != model else { return false }
        let resized = new.session.count != model.session.count
            || (new.today?.count ?? 0) != (model.today?.count ?? 0)
            || new.fontSize != model.fontSize
        model = new
        needsDisplay = true
        return resized
    }

    // MARK: Metrics

    private var sessionFont: NSFont {
        // Tabular figures are non-negotiable: a ticking clock whose digits
        // change width is unusable in peripheral vision.
        .monospacedDigitSystemFont(ofSize: model.fontSize, weight: model.weight)
    }

    private var todayFont: NSFont {
        .monospacedDigitSystemFont(ofSize: todayFontSize, weight: .regular)
    }

    private func width(of text: String, font: NSFont) -> CGFloat {
        let template = TimeFormatter.widthTemplate(for: text)
        return NSAttributedString(string: template, attributes: [.font: font]).size().width
    }

    /// The size the panel should be for the current model.
    ///
    /// Stacked rather than side by side: the session time is what you glance at,
    /// and giving it the top line of its own makes it readable without reading.
    override var fittingSize: NSSize {
        let session = sessionFont
        let sessionWidth = width(of: model.session, font: session)
        let todayWidth = model.today.map { width(of: $0, font: todayFont) } ?? 0

        var height = verticalPadding * 2 + lineHeight(session)
        if model.today != nil { height += lineGap + lineHeight(todayFont) }

        return NSSize(width: (max(sessionWidth, todayWidth) + horizontalPadding * 2).rounded(),
                      height: height.rounded())
    }

    private func lineHeight(_ font: NSFont) -> CGFloat { font.ascender - font.descender }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let session = sessionFont
        let today = todayFont

        let sessionBox = bounds.height - verticalPadding - lineHeight(session)
        draw(model.session, font: session, color: .labelColor, boxY: sessionBox)

        guard let todayText = model.today else { return }
        draw(todayText, font: today,
             color: NSColor.labelColor.withAlphaComponent(0.62),
             boxY: sessionBox - lineGap - lineHeight(today))
    }

    private func draw(_ text: String, font: NSFont, color: NSColor, boxY: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color, .kern: 0,
        ]
        let string = NSAttributedString(string: text, attributes: attrs)
        // Centred within a slot as wide as the widest same-shaped value. With
        // tabular figures that slot cannot change width as the digits roll over,
        // so the pill never breathes.
        let slot = width(of: text, font: font)
        let x = (bounds.width - slot) / 2 + (slot - string.size().width) / 2
        string.draw(at: NSPoint(x: x, y: boxY))
    }

    // MARK: Accessibility
    //
    // Hand-rolled, because drawing by hand means VoiceOver gets nothing for free.

    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }

    override func accessibilityLabel() -> String? { "Elapse" }

    override func accessibilityValue() -> Any? {
        guard let today = model.today else { return model.session }
        return "\(model.session) this session, \(today) today"
    }
}
