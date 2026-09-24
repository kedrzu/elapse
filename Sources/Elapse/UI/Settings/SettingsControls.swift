import SwiftUI

/// The window's one button shape.
///
/// A `ButtonStyle` over a real `Button`, not a rectangle with a tap gesture:
/// the native control already implements keyboard activation, Full Keyboard
/// Access, the pressed state and VoiceOver, and every one of those would have
/// to be written again to gain nothing but a fill colour.
struct SettingsButtonStyle: ButtonStyle {

    /// 10 for a word; a square icon button asks for less so it comes out 24 × 24.
    var horizontalPadding: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        StyleBody(configuration: configuration, horizontalPadding: horizontalPadding)
    }

    /// Nested so the hover state has somewhere to live — a `ButtonStyle` is not
    /// a `View` and cannot hold `@State` itself.
    private struct StyleBody: View {
        let configuration: Configuration
        let horizontalPadding: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(SettingsFonts.buttonLabel)
                .foregroundStyle(hovering && isEnabled
                    ? SettingsPalette.onGlass
                    : SettingsPalette.onGlass2)
                .padding(.horizontal, horizontalPadding)
                .frame(height: SettingsMetrics.fieldHeight)
                .opacity(isEnabled ? 1 : 0.4)
                .background(configuration.isPressed
                    ? SettingsPalette.accentSoft
                    : SettingsPalette.controlFill,
                    in: .rect(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
                        .strokeBorder(SettingsPalette.controlStroke, lineWidth: 1)
                }
                .contentShape(.rect(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous))
                .onHover { hovering = $0 }
        }
    }
}

/// The window's switch: the system's, tinted.
///
/// Under `.darkAqua` the stock switch already looks like it belongs here, and
/// re-drawing it is the fastest way to lose VoiceOver, Full Keyboard Access and
/// the Increase Contrast treatment in one move.
struct SettingsToggle: View {

    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(SettingsPalette.accent)
    }
}

/// The text-size control, and the only setting in this window that is still a
/// slider.
///
/// Size is set by looking at the pill — which is peeking for exactly as long as
/// this window is open, by design — not by typing a number into it. The mono
/// readout beside it is there so the value is still nameable.
struct SettingsSlider: View {

    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $value, in: range, step: step)
                .tint(SettingsPalette.accent)
                .controlSize(.small)

            Text("\(Int(value.rounded())) \(unit)")
                .font(SettingsFonts.mono(11))
                .foregroundStyle(SettingsPalette.onGlass2)
                .monospacedDigit()
                .accessibilityHidden(true)
        }
    }
}
