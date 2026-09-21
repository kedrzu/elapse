import SwiftUI

/// A line of secondary copy under an option, with a severity and sometimes a
/// button. Only the login item has any, and only when something is wrong.
struct SettingsNote {

    enum Kind {
        case info
        case warning
        case error
    }

    let kind: Kind
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    @MainActor var tint: Color {
        switch kind {
        case .info: SettingsPalette.onGlass3
        case .warning: SettingsPalette.accent
        case .error: SettingsPalette.danger
        }
    }
}

/// One option: what it is called, what it does, and the control that changes it.
///
/// The description is not optional and not a tooltip. The window this replaced
/// had thirteen headers, six of which explained nothing at all and the rest of
/// which hid a sentence behind a half-second hover — for an app whose pill is
/// invisible for the first forty-five minutes of every session, so "what does
/// this do" could not be answered by looking either.
struct SettingsRow<Control: View>: View {

    let title: String
    let description: String
    var note: SettingsNote?
    /// Set when the control manages its own VoiceOver label — `NumberField`
    /// does, because it is three elements rather than one and a label pinned to
    /// the wrapper would land on the wrong one.
    var controlDescribesItself = false
    @ViewBuilder var control: () -> Control

    /// The row is dimmed by the same flag that removes the control from the
    /// focus loop, so `.disabled(…)` on the row is the only thing a call site
    /// has to say.
    @Environment(\.isEnabled) private var isEnabled

    init(_ row: SettingsStrings.Row,
         note: SettingsNote? = nil,
         controlDescribesItself: Bool = false,
         @ViewBuilder control: @escaping () -> Control) {
        self.title = row.title
        self.description = row.description
        self.note = note
        self.controlDescribesItself = controlDescribesItself
        self.control = control
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.descriptionGap) {
            HStack(spacing: SettingsMetrics.rowGap) {
                Text(title)
                    .font(SettingsFonts.rowTitle)
                    .foregroundStyle(SettingsPalette.onGlass)
                    .accessibilityHidden(true)

                Spacer(minLength: 8)

                describedControl
                    .frame(width: SettingsMetrics.controlColumn,
                           height: SettingsMetrics.fieldHeight,
                           alignment: .trailing)
            }
            // Full width, under the control as well as under the title. The
            // sentence is the point of this row; boxing it into the left column
            // cost it a third line apiece and the window a third of its height.
            Text(description)
                .font(SettingsFonts.rowDescription)
                .foregroundStyle(SettingsPalette.onGlass3)
                // Wraps rather than truncating. A half-shown sentence is worse
                // than the tooltip this replaced.
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
        // The note deliberately sits outside this: it is what explains *why* a
        // row is switched off, so it is the one thing in a disabled row that
        // must stay at full strength.
        .opacity(isEnabled ? 1 : 0.4)
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.top, SettingsMetrics.rowPaddingV)
        .padding(.bottom, note == nil ? SettingsMetrics.rowPaddingV : 0)
        .accessibilityElement(children: .contain)
        .overlay(alignment: .bottom) { if note == nil { Hairline() } }

        if let note {
            noteView(note)
                .padding(.horizontal, SettingsMetrics.rowPaddingH)
                .padding(.top, 6)
                .padding(.bottom, SettingsMetrics.rowPaddingV)
                .overlay(alignment: .bottom) { Hairline() }
        }
    }

    @ViewBuilder
    private var describedControl: some View {
        if controlDescribesItself {
            control()
        } else {
            control()
                .accessibilityLabel(title)
                .accessibilityHint(description)
        }
    }

    private func noteView(_ note: SettingsNote) -> some View {
        HStack(spacing: 8) {
            Text(note.text)
                .font(SettingsFonts.note)
                .foregroundStyle(note.tint)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle = note.actionTitle, let action = note.action {
                Button(actionTitle, action: action)
                    .buttonStyle(SettingsButtonStyle())
            }

            Spacer(minLength: 0)
        }
    }
}
