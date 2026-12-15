import AppKit

/// What the day's-output capsule shows, as plain numbers.
///
/// Free of `DailyOutputSummary` on purpose: `make hud-preview` compiles this
/// file without the GitHub core, and the mapping from a summary is one line in
/// `HUDController.capsuleModel`.
struct OutputCapsuleModel: Equatable, Sendable {
    var landed: Int
    var landedNorm: Double?
    var stacks: Int
    var stacksNorm: Double?
    var openedPRs: Int
    var added: Int
    var deleted: Int
    /// Landed commits with no known size, so the line counts are partial when
    /// this is above zero. Not drawn yet.
    var landedWithoutSize: Int = 0
    var showLines: Bool = false
    /// Why the numbers are grey; nil while they are fresh.
    var stale: OutputStaleness?
    /// The pill's scale — `Settings.fontSize`.
    var scale: CGFloat = 20

    var isStale: Bool { stale != nil }
}

/// Why the capsule's numbers are greyed out.
enum OutputStaleness: Equatable, Sendable {
    /// The last successful poll was this long ago — already rounded down to
    /// the unit `OutputCapsule.ageText` shows, so the model only changes when
    /// the text does.
    case age(TimeInterval)
    /// No poll has ever succeeded and the last one failed: the cloud alone,
    /// with no age to give.
    case neverFetched
}

/// The capsule's arithmetic and colour policy, as pure functions.
///
/// Ratios are read off `design.pen` frame `jfdpL` (variant A) at the pill's
/// default scale of 20, so the capsule tracks the text-size setting exactly as
/// the pill does.
@MainActor
enum OutputCapsule {

    // MARK: Squares

    enum Square: Equatable, Sendable {
        /// Done, and within the usual day.
        case filled
        /// Done, past the usual day.
        case aboveNorm
        /// The rest of the usual day, not done yet.
        case empty
    }

    enum Kind: Sendable { case landed, stacks }

    /// The norm as a number of squares; no norm draws none.
    static func normSlots(_ norm: Double?) -> Int {
        guard let norm, norm > 0 else { return 0 }
        return Int(norm.rounded())
    }

    /// Every square of one band, in fill order: column by column, top first.
    static func squares(count: Int, norm: Double?) -> [Square] {
        let count = max(0, count)
        let normSlots = normSlots(norm)
        return (0..<max(count, normSlots)).map { index in
            if index >= count { return .empty }
            return index < normSlots ? .filled : .aboveNorm
        }
    }

    /// Two squares to a column.
    static func columns(slots: Int) -> Int { (max(0, slots) + 1) / 2 }

    // MARK: Numbers

    /// The day against the usual day, in whole percent; nil with nothing done
    /// or nothing to compare with.
    static func percent(count: Int, norm: Double?) -> Int? {
        guard count > 0, let norm, norm > 0 else { return nil }
        return Int((Double(count) / norm * 100).rounded())
    }

    /// `312`, `1,3k`, `14k` — one decimal in the thousands, none past ten
    /// thousand, the locale's own decimal separator.
    static func abbreviated(_ value: Int, locale: Locale = .current) -> String {
        let value = max(0, value)
        guard value >= 1000 else { return "\(value)" }
        let thousands = Double(value) / 1000
        // 9 960 rounds to 10,0k at one decimal; that already belongs to the
        // no-decimals grammar.
        if (thousands * 10).rounded() >= 100 {
            return "\(Int(thousands.rounded()))k"
        }
        return thousands.formatted(.number.precision(.fractionLength(1)).locale(locale)
                                       .grouping(.never)) + "k"
    }

    static func addedText(_ value: Int, locale: Locale = .current) -> String {
        "+" + abbreviated(value, locale: locale)
    }

    /// U+2212, not a hyphen: it is a sign, and it sits level with the plus.
    static func deletedText(_ value: Int, locale: Locale = .current) -> String {
        "\u{2212}" + abbreviated(value, locale: locale)
    }

    // MARK: Age

    /// How old the numbers may get before they go grey: six five-minute polls
    /// missed in a row. Not divided under `ELAPSE_FAST`, unlike the work
    /// thresholds — it is measured against the poller's cadence, which is a
    /// fixed five minutes in every mode, so a 30-second threshold would grey
    /// the capsule between any two polls.
    static let staleAfter: TimeInterval = 30 * 60

    /// Whether the numbers are stale and how that shows, from when a poll last
    /// succeeded and whether the last one failed. A failure alone greys
    /// nothing while the numbers are younger than `staleAfter`; a first poll
    /// still in flight greys nothing either.
    static func staleness(lastSuccess: Date?, failing: Bool, now: Date) -> OutputStaleness? {
        guard let lastSuccess else { return failing ? .neverFetched : nil }
        let age = now.timeIntervalSince(lastSuccess)
        guard age >= staleAfter else { return nil }
        return .age(shownAge(age))
    }

    /// The age rounded down to the unit it is shown in — the minute, the hour
    /// or the day.
    static func shownAge(_ seconds: TimeInterval) -> TimeInterval {
        let seconds = max(0, seconds)
        let unit: TimeInterval = seconds >= 86_400 ? 86_400 : seconds >= 3600 ? 3600 : 60
        return (seconds / unit).rounded(.down) * unit
    }

    /// `35 min`, `3 h`, `2 d` — units only, like the rest of the capsule.
    static func ageText(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(seconds / 60))
        if minutes >= 24 * 60 {
            let days = minutes / (24 * 60)
            return String(localized: "hud.capsule.age.days", defaultValue: "\(days) d",
                          comment: "Output capsule: how old stale numbers are, in whole days. Unit symbol only, as short as possible")
        }
        if minutes >= 60 {
            let hours = minutes / 60
            return String(localized: "hud.capsule.age.hours", defaultValue: "\(hours) h",
                          comment: "Output capsule: how old stale numbers are, in whole hours. Unit symbol only, as short as possible")
        }
        return String(localized: "hud.capsule.age.minutes", defaultValue: "\(minutes) min",
                      comment: "Output capsule: how old stale numbers are, in whole minutes. Unit symbol only, as short as possible")
    }

    // MARK: Palette

    private static func hex(_ rgba: UInt32) -> HUDColor {
        HUDColor(red: CGFloat((rgba >> 24) & 0xFF) / 255,
                 green: CGFloat((rgba >> 16) & 0xFF) / 255,
                 blue: CGFloat((rgba >> 8) & 0xFF) / 255,
                 alpha: CGFloat(rgba & 0xFF) / 255)
    }

    struct SquareStyle: Equatable, Sendable {
        var fill: HUDColor?
        var stroke: HUDColor?
    }

    static func style(_ square: Square, kind: Kind, stale: Bool) -> SquareStyle {
        if stale {
            return square == .empty ? SquareStyle(fill: nil, stroke: hex(0xFFFFFF2E))
                                    : SquareStyle(fill: hex(0xFFFFFF40), stroke: nil)
        }
        switch (square, kind) {
        case (.filled, .landed): return SquareStyle(fill: hex(0xA371F7FF), stroke: nil)
        case (.filled, .stacks): return SquareStyle(fill: hex(0x3FB950FF), stroke: nil)
        case (.aboveNorm, .landed): return SquareStyle(fill: hex(0xCDB0FFFF), stroke: hex(0xFFFFFFCC))
        case (.aboveNorm, .stacks): return SquareStyle(fill: hex(0x8BE69AFF), stroke: hex(0xFFFFFFCC))
        case (.empty, .landed): return SquareStyle(fill: nil, stroke: hex(0xA371F773))
        case (.empty, .stacks): return SquareStyle(fill: nil, stroke: hex(0x3FB95073))
        }
    }

    /// Light tint at or past the usual day, receded below it.
    static func percentColor(_ percent: Int, kind: Kind, stale: Bool) -> HUDColor {
        guard !stale, percent >= 100 else { return dim }
        return kind == .landed ? hex(0xE2C5FFFF) : hex(0xAFF5B4FF)
    }

    private static func kindColor(_ kind: Kind, stale: Bool) -> HUDColor {
        if stale { return hex(0xFFFFFF40) }
        return kind == .landed ? hex(0xA371F7FF) : hex(0x3FB950FF)
    }

    private static let dim = hex(0xFFFFFF59)
    private static let staleMark = hex(0xFFFFFF73)
    private static let addedColor = hex(0x86D69AFF)
    private static let deletedColor = hex(0xF0907FFF)

    // MARK: Metrics

    struct Metrics {
        let scale: CGFloat
        let padTop, padBottom, padSide: CGFloat
        let sectionGap, ruleWidth, ruleHeight: CGFloat
        let square, squareRadius, squareGap, bandGap, squareStroke: CGFloat
        let countSize, smallSize, tracking: CGFloat
        let countSlot, rowGap, iconSide, prIconSide, prLead, prGap: CGFloat
        let staleIconSide, staleGap: CGFloat
        /// Between the pill and the capsule.
        let gap: CGFloat
        let cornerRadius, strokeWidth: CGFloat

        init(scale: CGFloat) {
            self.scale = scale
            padTop = scale * 0.60
            padBottom = scale * 0.65
            padSide = scale * 0.90
            sectionGap = scale * 0.70
            ruleWidth = 1
            ruleHeight = scale * 1.50
            square = scale * 0.40
            squareRadius = scale * 0.075
            squareGap = scale * 0.10
            bandGap = scale * 0.20
            squareStroke = 1
            countSize = scale * 0.50
            smallSize = scale * 0.45
            tracking = scale * -0.015
            countSlot = scale * 0.70
            rowGap = scale * 0.30
            iconSide = scale * 0.50
            prIconSide = scale * 0.45
            prLead = scale * 0.10
            prGap = scale * 0.15
            staleIconSide = scale * 0.55
            staleGap = scale * 0.25
            // Whole points, like every width that reaches the window frame.
            gap = (scale * 0.40).rounded()
            cornerRadius = scale * 0.70
            strokeWidth = 1
        }

        /// The pill's own height, by its own definition.
        var height: CGFloat { HUDContentView.Metrics(scale: scale).height }
        var bandHeight: CGFloat { square * 2 + squareGap }
    }

    // MARK: Layout

    struct Box: Equatable, Sendable {
        var rect: NSRect
        var radius: CGFloat
        var style: SquareStyle
    }

    struct Layout: Equatable, Sendable {
        var size: NSSize
        var cornerRadius: CGFloat
        var strokeWidth: CGFloat
        var squareStroke: CGFloat
        var squares: [Box]
        var rules: [NSRect]
        var texts: [HUDRenderState.Text]
        var icons: [HUDRenderState.Icon]
    }

    private static func font(size: CGFloat) -> NSFont {
        HUDFonts.value(size: size, weight: .regular)
    }

    private static func width(_ text: String, size: CGFloat, tracking: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        return HUDContentView.attributed(text, font: font(size: size), tracking: tracking,
                                         color: .white).size().width
    }

    /// Every frame and colour in the capsule, from the model alone.
    ///
    /// Sections left to right: the grid (dropped when neither band has a
    /// square), the legend, the lines when asked for, the age when stale — a
    /// hairline between each pair. Each legend and lines row sits level with
    /// its band.
    static func layout(_ model: OutputCapsuleModel) -> Layout {
        let m = Metrics(scale: model.scale)
        let stale = model.isStale
        let height = m.height
        let centreY = m.padBottom + (height - m.padTop - m.padBottom) / 2
        let topRow = centreY + m.bandGap / 2 + m.bandHeight / 2
        let bottomRow = centreY - m.bandGap / 2 - m.bandHeight / 2

        var squares: [Box] = []
        var rules: [NSRect] = []
        var texts: [HUDRenderState.Text] = []
        var icons: [HUDRenderState.Icon] = []

        func text(_ string: String, x: CGFloat, rowCentre: CGFloat, size: CGFloat,
                  color: HUDColor) {
            // Centred on the cap height, which is where a row of digits sits.
            let face = font(size: size)
            let baseline = rowCentre - face.capHeight / 2
            texts.append(HUDRenderState.Text(
                string: string, origin: NSPoint(x: x, y: baseline + face.descender),
                fontSize: size, face: .counter(medium: false), tracking: m.tracking,
                color: color))
        }

        func icon(_ name: String, x: CGFloat, centreY: CGFloat, side: CGFloat, tint: HUDColor) {
            icons.append(HUDRenderState.Icon(
                name: name, bakedSide: side, tint: tint,
                rect: NSRect(x: x, y: centreY - side / 2, width: side, height: side),
                opacity: 1))
        }

        var cursor = m.padSide
        var sections = 0
        func beginSection() {
            if sections > 0 {
                cursor += m.sectionGap
                rules.append(NSRect(x: cursor, y: centreY - m.ruleHeight / 2,
                                    width: m.ruleWidth, height: m.ruleHeight))
                cursor += m.ruleWidth + m.sectionGap
            }
            sections += 1
        }

        // Grid.
        let bands: [(Kind, [Square], CGFloat)] = [
            (.landed, Self.squares(count: model.landed, norm: model.landedNorm), topRow),
            (.stacks, Self.squares(count: model.stacks, norm: model.stacksNorm), bottomRow),
        ]
        let gridColumns = bands.map { columns(slots: $0.1.count) }.max() ?? 0
        if gridColumns > 0 {
            beginSection()
            for (kind, band, rowCentre) in bands {
                let bandTop = rowCentre + m.bandHeight / 2
                for (index, square) in band.enumerated() {
                    let column = CGFloat(index / 2), row = CGFloat(index % 2)
                    let rect = NSRect(x: cursor + column * (m.square + m.squareGap),
                                      y: bandTop - m.square - row * (m.square + m.squareGap),
                                      width: m.square, height: m.square)
                    squares.append(Box(rect: rect, radius: m.squareRadius,
                                       style: style(square, kind: kind, stale: stale)))
                }
            }
            cursor += CGFloat(gridColumns) * m.square + CGFloat(gridColumns - 1) * m.squareGap
        }

        // Legend. The counts share one right-aligned slot so both icons line up.
        beginSection()
        let countColor = stale ? hex(0xFFFFFFB8) : hex(0xFFFFFFFF)
        let landedCount = "\(model.landed)", stacksCount = "\(model.stacks)"
        let slot = max(m.countSlot,
                       width(landedCount, size: m.countSize, tracking: m.tracking),
                       width(stacksCount, size: m.countSize, tracking: m.tracking))
        var legendWidth: CGFloat = 0
        let rows: [(Kind, String, String, Double?, CGFloat)] = [
            (.landed, landedCount, "git-merge", model.landedNorm, topRow),
            (.stacks, stacksCount, "layers", model.stacksNorm, bottomRow),
        ]
        for (kind, count, glyph, norm, rowCentre) in rows {
            let countWidth = width(count, size: m.countSize, tracking: m.tracking)
            text(count, x: cursor + slot - countWidth, rowCentre: rowCentre,
                 size: m.countSize, color: countColor)
            var x = cursor + slot + m.rowGap
            icon(glyph, x: x, centreY: rowCentre, side: m.iconSide,
                 tint: kindColor(kind, stale: stale))
            x += m.iconSide
            let value = kind == .landed ? model.landed : model.stacks
            if let percent = Self.percent(count: value, norm: norm) {
                let string = "\(percent)%"
                x += m.rowGap
                text(string, x: x, rowCentre: rowCentre, size: m.smallSize,
                     color: percentColor(percent, kind: kind, stale: stale))
                x += width(string, size: m.smallSize, tracking: m.tracking)
            }
            // The PR scale only once there is a pull request to count — the
            // morning row is the count and its glyph alone.
            if kind == .stacks, model.openedPRs > 0 {
                let prs = "\(model.openedPRs)"
                x += m.rowGap + m.prLead
                text(prs, x: x, rowCentre: rowCentre, size: m.smallSize, color: dim)
                x += width(prs, size: m.smallSize, tracking: m.tracking) + m.prGap
                icon("git-pull-request", x: x, centreY: rowCentre, side: m.prIconSide, tint: dim)
                x += m.prIconSide
            }
            legendWidth = max(legendWidth, x - cursor)
        }
        cursor += legendWidth

        // Lines, right-aligned.
        if model.showLines {
            beginSection()
            let added = addedText(model.added), deleted = deletedText(model.deleted)
            let addedWidth = width(added, size: m.countSize, tracking: m.tracking)
            let deletedWidth = width(deleted, size: m.countSize, tracking: m.tracking)
            let column = max(addedWidth, deletedWidth)
            text(added, x: cursor + column - addedWidth, rowCentre: topRow, size: m.countSize,
                 color: stale ? dim : addedColor)
            text(deleted, x: cursor + column - deletedWidth, rowCentre: bottomRow, size: m.countSize,
                 color: stale ? dim : deletedColor)
            cursor += column
        }

        // Age: the cloud over how old the numbers are, centred as one block —
        // or the cloud alone, centred, when there is no age to give.
        switch model.stale {
        case nil:
            break
        case .neverFetched:
            beginSection()
            icon("cloud-off", x: cursor, centreY: centreY, side: m.staleIconSide, tint: staleMark)
            cursor += m.staleIconSide
        case .age(let age):
            beginSection()
            let string = ageText(age)
            let ageWidth = width(string, size: m.smallSize, tracking: m.tracking)
            let column = max(ageWidth, m.staleIconSide)
            let face = font(size: m.smallSize)
            let block = m.staleIconSide + m.staleGap + face.capHeight
            let top = centreY + block / 2
            icon("cloud-off", x: cursor + (column - m.staleIconSide) / 2,
                 centreY: top - m.staleIconSide / 2, side: m.staleIconSide, tint: staleMark)
            let ageCentre = top - m.staleIconSide - m.staleGap - face.capHeight / 2
            text(string, x: cursor + (column - ageWidth) / 2, rowCentre: ageCentre,
                 size: m.smallSize, color: staleMark)
            cursor += column
        }

        let size = NSSize(width: (cursor + m.padSide).rounded(), height: height)
        return Layout(size: size,
                      cornerRadius: HUDContentView.cornerRadius(scale: model.scale, size: size),
                      strokeWidth: m.strokeWidth,
                      squareStroke: m.squareStroke,
                      squares: squares,
                      rules: rules,
                      texts: texts,
                      icons: icons)
    }

    /// How much the capsule adds to the panel's width: nothing without one.
    static func span(_ model: OutputCapsuleModel?) -> CGFloat {
        guard let model else { return 0 }
        return Metrics(scale: model.scale).gap + layout(model).size.width
    }

    /// The panel: the pill, then the gap and the capsule.
    static func panelSize(pill: NSSize, capsuleSpan: CGFloat) -> NSSize {
        NSSize(width: pill.width + capsuleSpan, height: pill.height)
    }
}
