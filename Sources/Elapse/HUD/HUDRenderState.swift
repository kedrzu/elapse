import AppKit

/// A colour as four numbers rather than an `NSColor`.
///
/// `NSColor` is not usefully `Equatable` across colour spaces — two objects
/// naming the same amber compare unequal if one came from a catalogue and the
/// other from `srgbRed:` — and it carries a resolution context this type has no
/// business holding. Four sRGB components interpolate correctly, compare
/// exactly, and let the whole render state be a plain value a test can write
/// down.
struct HUDColor: Hashable, Sendable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat

    static let clear = HUDColor(red: 0, green: 0, blue: 0, alpha: 0)

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Converted once, at the edge. A colour that failed to convert degrades to
    /// opaque white, which is wrong but legible — the alternative is a pill with
    /// an invisible number.
    init(_ color: NSColor) {
        let srgb = color.usingColorSpace(.sRGB) ?? .white
        self.init(red: srgb.redComponent, green: srgb.greenComponent,
                  blue: srgb.blueComponent, alpha: srgb.alphaComponent)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    /// An element's opacity multiplied into its colour, which is how every
    /// fade in this file is expressed. One mechanism rather than two: the
    /// drawing code never has to ask whether something is fading.
    func fading(to opacity: CGFloat) -> HUDColor {
        var copy = self
        copy.alpha *= opacity
        return copy
    }

    static func lerp(_ a: HUDColor, _ b: HUDColor, _ t: CGFloat) -> HUDColor {
        if t <= 0 { return a }
        if t >= 1 { return b }
        return HUDColor(red: a.red + (b.red - a.red) * t,
                        green: a.green + (b.green - a.green) * t,
                        blue: a.blue + (b.blue - a.blue) * t,
                        alpha: a.alpha + (b.alpha - a.alpha) * t)
    }
}

/// The curve every transition is read through.
///
/// One definition, in one place, because the transition's *feel* is a single
/// decision and three copies of a cubic is how it stops being one. Ease-in-out:
/// the pill leaves rest and arrives at rest, which is what a rearrangement of
/// furniture looks like. The cost is a handover: a re-target restarts the curve
/// at zero velocity, so a state change arriving mid-flight can stall for a
/// frame or two. If that ever reads badly in use, `easeOut` is the one-line
/// answer and it lives right here.
enum HUDEasing {

    static func easeInOut(_ t: CGFloat) -> CGFloat {
        let t = min(max(t, 0), 1)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    static func easeOut(_ t: CGFloat) -> CGFloat {
        let t = min(max(t, 0), 1)
        return 1 - pow(1 - t, 3)
    }
}

/// Everything the pill draws, with every decision already made.
///
/// `HUDContentView.Layout` answers *where*; `HUDPalette` answers *what colour*;
/// this is the two of them resolved together and nothing else. It exists for
/// one reason: a shape you can interpolate. `interpolated(from:to:t:)` returns
/// the same type it consumes, which is what makes re-targeting mid-flight free
/// — the new starting point is literally the pixels already on screen — and
/// what lets every animation test be a comparison of values with no AppKit view
/// harness anywhere near it.
///
/// Note what is *not* here: the model, the scale, the accent. Interpolating a
/// fractional scale and re-running `layout` every frame would measure strings
/// sixty times a second and still land inexactly on its own endpoints, because
/// `Layout.size` is rounded. We interpolate resolved geometry, never the model.
struct HUDRenderState: Equatable, Sendable {

    /// The two faces, as a value.
    ///
    /// A weight is not interpolable — there is no face between Regular and
    /// Medium — so it switches at the midpoint while the size runs continuously
    /// underneath it. Under a simultaneous size and colour change that swap is
    /// invisible.
    enum Face: Equatable, Sendable {
        case counter(medium: Bool)
        case label

        func font(size: CGFloat) -> NSFont {
            switch self {
            case .counter(let medium):
                return HUDFonts.value(size: size, weight: medium ? .medium : .regular)
            case .label:
                return HUDFonts.label(size: size)
            }
        }
    }

    struct Text: Equatable, Sendable {
        var string: String
        /// Lower-left of the line fragment, which is where `draw(at:)` wants it.
        ///
        /// Baselines are interpolated as *positions*, never recomputed from an
        /// interpolated font: `capHeight` and `descender` are not linear in
        /// size, so re-deriving them would put the two lines of a column on
        /// subtly wrong baselines mid-flight and miss the endpoints outright.
        var origin: NSPoint
        var fontSize: CGFloat
        var face: Face
        var tracking: CGFloat
        var color: HUDColor
    }

    struct Icon: Equatable, Sendable {
        var name: String
        /// The side the bitmap is baked at and the colour it is baked in, both
        /// taken from an *endpoint* and never interpolated.
        ///
        /// `HUDContentView`'s symbol cache is keyed `(name, side, colour)`. A
        /// tint that moved every frame would mint a cache entry per frame and
        /// undo the entire reason that class draws by hand. Two glyphs
        /// cross-fading costs two entries — both of which the app would have
        /// baked anyway for the two resting states.
        var bakedSide: CGFloat
        var tint: HUDColor
        /// Where the baked bitmap lands this frame. Equal to `bakedSide` square
        /// at both endpoints, so a pill at rest is always drawn 1:1 and crisp.
        var rect: NSRect
        var opacity: CGFloat
    }

    struct Tile: Equatable, Sendable {
        var rect: NSRect
        var radius: CGFloat
        var fill: HUDColor
        var opacity: CGFloat
        /// One at rest, two mid-cross-fade.
        var icons: [Icon]
    }

    struct Column: Equatable, Sendable {
        /// Identity across states, and the reason `PRACA` shrinks and recolours
        /// on its way from primary to secondary instead of cross-fading with
        /// itself. The label is the only thing about a column that is stable:
        /// its value ticks, its size and colour depend on which state it is in,
        /// and its index moves as columns come and go around it.
        var id: String
        var label: Text
        var value: Text
        var opacity: CGFloat
    }

    struct Rule: Equatable, Sendable {
        var rect: NSRect
        var color: HUDColor
        var opacity: CGFloat
    }

    var size: NSSize
    var cornerRadius: CGFloat
    var strokeWidth: CGFloat
    var stroke: HUDColor
    var tile: Tile?
    var columns: [Column]
    var rules: [Rule]

    static let empty = HUDRenderState(size: .zero, cornerRadius: 0, strokeWidth: 0,
                                      stroke: .clear, tile: nil, columns: [], rules: [])

    // MARK: Interpolation

    /// The whole animation, as a pure function.
    ///
    /// **The row moves as one body.** A column that exists at only one end does
    /// not fade in where it will land — that puts it directly in the path of
    /// the column still travelling across that spot, and two half-transparent
    /// numbers on the same pixels is the one thing this pill must never look
    /// like. Instead it enters from *outside the leading edge*, offset by
    /// exactly as far as the surviving columns travel, so the whole row
    /// translates rigidly and nothing ever passes through anything. The pill
    /// clips it on the way in, which is the reading we want: the new column
    /// slides out from under the edge as the tile makes room ahead of it.
    ///
    /// **Departures finish before arrivals begin.** Fades are staggered around
    /// `handover` while the geometry runs the full span, so the crowded middle
    /// of the transition holds one legible arrangement rather than two faint
    /// ones on top of each other.
    ///
    /// The three identities: the tile matches by presence — absent at one end
    /// it takes the other end's rect shrunk about its own centre, so it
    /// materialises in place rather than flying in from the pill's corner;
    /// a column matches by **label**, which is the only stable thing about it
    /// (its value ticks, its size depends on the state, its index moves); a
    /// rule matches by index.
    ///
    /// Strings do not interpolate: a column present in `to` carries `to`'s
    /// string from t = 0. The only column that survives a real transition is
    /// `PRACA`, whose value goes from the live session to the frozen session the
    /// break interrupted — the same number — so there is nothing to see.
    static func interpolated(from a: Self, to b: Self, t rawT: CGFloat) -> Self {
        let t = min(max(rawT, 0), 1)
        let interior = t > 0 && t < 1

        // How far the row travels, read off the first column that exists at
        // both ends. Every element that exists at only one end borrows it, so
        // they all move in lockstep. Nothing survives — a total replacement —
        // and there is no row to keep together, so everything fades in place.
        var travel: CGFloat = 0
        for target in b.columns {
            guard let origin = a.columns.first(where: { $0.id == target.id }) else { continue }
            travel = target.value.origin.x - origin.value.origin.x
            break
        }

        var columns: [Column] = []
        var consumed = Set<String>()
        for target in b.columns {
            consumed.insert(target.id)
            let origin = a.columns.first { $0.id == target.id }
                ?? vanished(target, shiftedBy: -travel)
            columns.append(lerp(origin, target, t, interior: interior))
        }
        // Whatever `b` has no word for, leaving with the row.
        for leaving in a.columns where !consumed.contains(leaving.id) {
            columns.append(lerp(leaving, vanished(leaving, shiftedBy: travel),
                                t, interior: interior))
        }

        let ruleCount = max(a.rules.count, b.rules.count)
        var rules: [Rule] = []
        for index in 0..<ruleCount {
            let origin = a.rules.indices.contains(index)
                ? a.rules[index] : vanished(b.rules[index], shiftedBy: -travel)
            let target = b.rules.indices.contains(index)
                ? b.rules[index] : vanished(a.rules[index], shiftedBy: travel)
            rules.append(Rule(rect: lerp(origin.rect, target.rect, t),
                              color: HUDColor.lerp(origin.color, target.color, t),
                              opacity: opacity(origin.opacity, target.opacity, t)))
        }

        return HUDRenderState(
            size: NSSize(width: lerp(a.size.width, b.size.width, t),
                         height: lerp(a.size.height, b.size.height, t)),
            cornerRadius: lerp(a.cornerRadius, b.cornerRadius, t),
            strokeWidth: lerp(a.strokeWidth, b.strokeWidth, t),
            stroke: HUDColor.lerp(a.stroke, b.stroke, t),
            tile: lerp(a.tile, b.tile, t),
            columns: columns,
            rules: rules)
    }

    /// Drops elements that are invisible *and* absent from the new target.
    ///
    /// Called only where a live interpolated state is adopted as the start of
    /// the next one, so a run of re-targets — work, pause, break, back, inside
    /// two seconds — cannot accumulate zero-opacity ghosts that every later
    /// frame then pays to lay out.
    func pruned(keeping target: Self) -> Self {
        var copy = self
        let wanted = Set(target.columns.map(\.id))
        copy.columns = columns.filter { $0.opacity > 0.001 || wanted.contains($0.id) }
        copy.rules = rules.enumerated().filter { index, rule in
            rule.opacity > 0.001 || target.rules.indices.contains(index)
        }.map(\.element)
        if let tile = copy.tile, tile.opacity <= 0.001, target.tile == nil { copy.tile = nil }
        return copy
    }

    // MARK: Element arithmetic

    /// How much of its own size an element has when it does not exist yet. Not
    /// zero: a tile scaling up from nothing reads as a pop, and the icon inside
    /// it would be a smear. Seven tenths is far enough to be a growth and near
    /// enough that the glyph stays a glyph the whole way.
    private static let vanishedScale: CGFloat = 0.7

    /// Where the transition hands over from what is leaving to what is
    /// arriving. Not one half: the eye needs the outgoing arrangement gone a
    /// beat before the incoming one is readable, or the middle of the
    /// transition is a smear.
    private static let handover: CGFloat = 0.45

    /// An opacity that fades out early or in late, depending on which way it
    /// is going. Exact at both endpoints, so a pill at rest is never partly
    /// transparent.
    private static func opacity(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        if b > a { return lerp(a, b, max(0, (t - handover) / (1 - handover))) }
        if b < a { return lerp(a, b, min(1, t / (1 - handover))) }
        return lerp(a, b, t)
    }

    private static func vanished(_ column: Column, shiftedBy dx: CGFloat) -> Column {
        var copy = column
        copy.opacity = 0
        copy.label.origin.x += dx
        copy.value.origin.x += dx
        return copy
    }

    private static func vanished(_ rule: Rule, shiftedBy dx: CGFloat) -> Rule {
        var copy = rule
        copy.opacity = 0
        copy.rect.origin.x += dx
        return copy
    }

    private static func vanished(_ tile: Tile) -> Tile {
        var copy = tile
        copy.opacity = 0
        copy.rect = shrunk(tile.rect)
        copy.radius = tile.radius * vanishedScale
        // The glyph keeps its opacity: the tile's own fade already carries it,
        // and stacking two fades makes the mark arrive late and greyish.
        copy.icons = tile.icons.map {
            var icon = $0
            icon.rect = shrunk($0.rect)
            return icon
        }
        return copy
    }

    private static func shrunk(_ rect: NSRect) -> NSRect {
        rect.insetBy(dx: rect.width * (1 - vanishedScale) / 2,
                     dy: rect.height * (1 - vanishedScale) / 2)
    }

    /// The endpoints are returned rather than computed.
    ///
    /// `a + (b - a) * 1` is not `b` in binary floating point — 0.949 plus its
    /// own complement lands a few ulps past one — and a pill at rest that is a
    /// few ulps off its designed colour is a pill whose resting state is a
    /// frame of an animation. Everything downstream inherits exactness from
    /// here: rects, sizes, colours, opacities.
    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        if t <= 0 { return a }
        if t >= 1 { return b }
        return a + (b - a) * t
    }

    private static func lerp(_ a: NSPoint, _ b: NSPoint, _ t: CGFloat) -> NSPoint {
        NSPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t))
    }

    private static func lerp(_ a: NSRect, _ b: NSRect, _ t: CGFloat) -> NSRect {
        NSRect(x: lerp(a.minX, b.minX, t), y: lerp(a.minY, b.minY, t),
               width: lerp(a.width, b.width, t), height: lerp(a.height, b.height, t))
    }

    /// Core Text caches rasterised glyphs per (font, size, transform). A font
    /// size that is different on every frame is a total cache miss on every
    /// glyph of every frame, and a cache that grows for the duration. Quantising
    /// to half a point turns a 20 → 13 shrink into at most fifteen distinct
    /// sizes, which reach steady state on the first pass — and half a point is
    /// well below what the eye resolves on a glyph that is also moving.
    ///
    /// It lives here, inside the pure function, rather than in the drawing
    /// layer: it is part of the contract the tests hold, not an invisible trick.
    /// The endpoints are exempt, so a pill at rest is always exactly its
    /// designed size.
    private static func lerp(fontSize a: CGFloat, _ b: CGFloat,
                             _ t: CGFloat, interior: Bool) -> CGFloat {
        let size = lerp(a, b, t)
        return interior ? (size * 2).rounded() / 2 : size
    }

    private static func lerp(_ a: Text, _ b: Text, _ t: CGFloat, interior: Bool) -> Text {
        // The destination's word from the first frame. Nothing in this pill
        // ever cross-fades two different strings in one slot: the only column
        // that survives a transition is `PRACA`, and the number it carries is
        // the same number on both sides of the break.
        Text(string: b.string,
             origin: lerp(a.origin, b.origin, t),
             fontSize: lerp(fontSize: a.fontSize, b.fontSize, t, interior: interior),
             // The weight has no midpoint, so it takes the nearer end.
             face: t < 0.5 ? a.face : b.face,
             tracking: lerp(a.tracking, b.tracking, t),
             color: HUDColor.lerp(a.color, b.color, t))
    }

    private static func lerp(_ a: Column, _ b: Column, _ t: CGFloat, interior: Bool) -> Column {
        Column(id: b.id,
               label: lerp(a.label, b.label, t, interior: interior),
               value: lerp(a.value, b.value, t, interior: interior),
               opacity: opacity(a.opacity, b.opacity, t))
    }

    private static func lerp(_ a: Tile?, _ b: Tile?, _ t: CGFloat) -> Tile? {
        switch (a, b) {
        case (nil, nil):
            return nil
        case (let a?, nil):
            return lerp(a, vanished(a), t)
        case (nil, let b?):
            return lerp(vanished(b), b, t)
        case (let a?, let b?):
            return lerp(a, b, t)
        }
    }

    private static func lerp(_ a: Tile, _ b: Tile, _ t: CGFloat) -> Tile {
        Tile(rect: lerp(a.rect, b.rect, t),
             radius: lerp(a.radius, b.radius, t),
             fill: HUDColor.lerp(a.fill, b.fill, t),
             opacity: opacity(a.opacity, b.opacity, t),
             icons: lerp(icons: a.icons, b.icons, t))
    }

    /// Glyphs are never matched to each other: there is no shape between a
    /// `pause` bar and a `coffee` cup. The two are drawn in the *same*
    /// travelling box and their opacities traded, so the mark stays put in the
    /// tile while it changes identity — a glyph that also slid would read as
    /// two icons passing each other.
    ///
    /// Each keeps its own baked side and tint; only the box moves. See `Icon`
    /// for why the tint must not interpolate.
    private static func lerp(icons a: [Icon], _ b: [Icon], _ t: CGFloat) -> [Icon] {
        guard let fromRect = a.first?.rect, let toRect = b.first?.rect else {
            return t < 0.5 ? a : b
        }
        let rect = lerp(fromRect, toRect, t)

        if a.count == 1, b.count == 1, a[0].name == b[0].name,
           a[0].tint == b[0].tint, a[0].bakedSide == b[0].bakedSide {
            var icon = a[0]
            icon.rect = rect
            icon.opacity = lerp(a[0].opacity, b[0].opacity, t)
            return [icon]
        }

        return a.map { icon in
            var copy = icon
            copy.rect = rect
            copy.opacity = lerp(icon.opacity, 0, t)
            return copy
        } + b.map { icon in
            var copy = icon
            copy.rect = rect
            copy.opacity = lerp(0, icon.opacity, t)
            return copy
        }
    }
}
