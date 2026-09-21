import AppKit
import SwiftUI

/// A typable number with a unit and a menu of the values worth having.
///
/// What it replaces was a `Stepper`: a read-only label between two arrows, so
/// setting the reminder to forty-five minutes from a default of five was nine
/// clicks and there was no other way to do it. Typing is the answer to that,
/// and the menu is the answer to typing — nobody wants to think up a number for
/// "how long before you should get up".
struct NumberField: View {

    @Binding var value: Double
    let range: ClosedRange<Double>
    /// One press of an arrow key, and the grid a typed value snaps to.
    let step: Double
    /// 0 for whole minutes, 1 for the half-minute pause threshold.
    var decimals: Int = 0
    /// `04:00` rather than `4:00`, for the hour field.
    var minimumIntegerDigits: Int = 1
    let unit: String
    /// Zero for the hour, whose `:00` is part of the number rather than a unit
    /// beside it — `04 :00` reads as two things.
    var unitSpacing: CGFloat = 4
    /// What the menu offers. Not the whole range — a list of thirty-six things
    /// is a worse way to pick a number than typing one.
    var presets: [Double] = []
    /// VoiceOver takes these from the row, which owns the words.
    let label: String
    let hint: String

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        // Two targets, split where the meaning splits: the number is typed,
        // everything after it opens the list. `min` and `:00` are the widest
        // things in the box that were doing nothing — a bare chevron is a
        // thirteen-point target, and hitting it was the price of the menu.
        HStack(spacing: unitSpacing) {
            number

            if presets.isEmpty {
                unitLabel
            } else {
                menu
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, presets.isEmpty ? 8 : 5)
        .frame(width: SettingsMetrics.fieldWidth, height: SettingsMetrics.fieldHeight)
        // Behind everything, so a click on the unit or on the padding lands
        // here and a click on the field or the menu is taken by them first.
        // Hitting a four-character number dead on was the whole target before.
        .background {
            Color.clear
                .contentShape(.rect(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous))
                .onTapGesture { focused = true }
        }
        .background(SettingsPalette.controlFill,
                    in: .rect(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous))
        // `.plain` has no focus ring of its own, and a number that can only be
        // reached with the mouse is not an improvement on a stepper.
        .overlay {
            RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
                .strokeBorder(focused ? SettingsPalette.focusStroke : SettingsPalette.controlStroke,
                              lineWidth: focused ? 1.5 : 1)
        }
        .onAppear { text = formatted }
        // Only while the caret is elsewhere. Committing writes `Settings`,
        // Observation re-renders, and syncing back into a live field would
        // reformat the string under the caret.
        .onChange(of: value) { if !focused { text = formatted } }
        .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
    }

    private var number: some View {
        TextField("", text: $text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .font(SettingsFonts.mono(12))
                .foregroundStyle(SettingsPalette.onGlass)
                .focused($focused)
                .onSubmit {
                    commit()
                    focused = false
                }
                // Discards rather than commits, and does not reach the window:
                // Escape in a text field means "never mind", not "close this".
                .onExitCommand {
                    text = formatted
                    focused = false
                }
                // The arrows are still here even though the buttons are gone.
                .onKeyPress(.upArrow) { nudge(+1); return .handled }
                .onKeyPress(.downArrow) { nudge(-1); return .handled }
                .accessibilityLabel(label)
                .accessibilityHint(hint)
                .accessibilityValue("\(text) \(unit)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: nudge(+1)
                    case .decrement: nudge(-1)
                    @unknown default: break
                    }
                }

    }

    private var unitLabel: some View {
        Text(unit)
            .font(SettingsFonts.mono(11, weight: .regular))
            .foregroundStyle(SettingsPalette.onGlass3)
            .accessibilityHidden(true)
    }

    /// Drawn here, opened by an invisible `Menu` laid over the top.
    ///
    /// Handing the label to `Menu` directly does not work: the borderless style
    /// lifts any `Text` out of it and re-draws it as the button's own title, in
    /// the button's own colour, on the far side of its own indicator — `45 min`
    /// came out as `45 ⌄ min`. An empty label has nothing to lift.
    private var menu: some View {
        HStack(spacing: 5) {
            unitLabel
            LucideIcon(name: "chevron-down", side: 11, tint: HUDPalette.secondaryLabel)
        }
        // Full height, so a click that lands a little above or below the word
        // still opens the list.
        .frame(height: SettingsMetrics.fieldHeight)
        .overlay {
            Menu {
                ForEach(presets, id: \.self) { preset in
                    Button(menuLabel(preset)) { choose(preset) }
                }
            } label: {
                Color.clear.contentShape(.rect)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .accessibilityLabel(SettingsStrings.presets)
        }
    }

    private var formatted: String {
        NumberFieldFormat.text(value, decimals: decimals,
                               minimumIntegerDigits: minimumIntegerDigits)
    }

    private func menuLabel(_ preset: Double) -> String {
        let number = NumberFieldFormat.text(preset, decimals: decimals,
                                            minimumIntegerDigits: minimumIntegerDigits)
        return unitSpacing == 0 ? number + unit : number + " " + unit
    }

    /// Parse, clamp, store, and then always re-format from what was actually
    /// stored — so the field can never show a number the settings do not hold.
    /// Nonsense and an empty field are the same thing and are ignored in
    /// silence: this is a preference, not a form with something to submit.
    private func commit() {
        if let parsed = NumberFieldFormat.parse(text) {
            let clamped = NumberFieldFormat.clamp(parsed, to: range, decimals: decimals)
            if clamped != value { value = clamped }
        }
        text = formatted
    }

    /// Leaves the caret in the field afterwards, so picking `30 min` and then
    /// deciding on 35 does not mean going back for a second click.
    private func choose(_ preset: Double) {
        let clamped = NumberFieldFormat.clamp(preset, to: range, decimals: decimals)
        if clamped != value { value = clamped }
        text = formatted
        focused = true
    }

    /// Commits first, so a typed-but-uncommitted number is what the arrow steps
    /// from rather than the stale stored one.
    private func nudge(_ direction: Double) {
        commit()
        let next = NumberFieldFormat.stepped(value, by: step * direction,
                                             in: range, decimals: decimals)
        if next != value { value = next }
        text = formatted
    }
}

/// The day-start hour, in the same control as every other number in this window.
///
/// It was a `Picker` over twelve hard-coded rows, which was a third idiom for
/// entering a number in a window that already had two. One language, one mono
/// rhythm, one way to type a value — and the twelve rows are still here, in the
/// menu, where they cost nothing.
struct HourField: View {

    @Binding var hour: Int
    let label: String
    let hint: String

    var body: some View {
        NumberField(value: Binding(get: { Double(hour) },
                                   set: { hour = Int($0.rounded()) }),
                    range: 0...11,
                    step: 1,
                    minimumIntegerDigits: 2,
                    unit: SettingsStrings.Unit.hour,
                    unitSpacing: 0,
                    presets: [0, 3, 4, 5, 6],
                    label: label,
                    hint: hint)
    }
}
