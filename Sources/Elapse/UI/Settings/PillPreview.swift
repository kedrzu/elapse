import AppKit
import SwiftUI

/// The pill, at its real size, over a stand-in for a desktop.
///
/// Drawn by the pill's own `HUDModel` and `HUDContentView` — the same bargain
/// as `make hud-preview` — so the text-size slider next to it moves a real
/// pill rather than an illustration of one. The numbers are the live ones.
struct PillPreview: View {

    let snapshot: EngineSnapshot
    let formatter: TimeFormatter
    let scale: Double

    var body: some View {
        // A pill hidden between peeks is still a session pill; the preview
        // shows what would be there if it were up.
        let presentation = snapshot.presentation == .hidden ? .session : snapshot.presentation
        let model = HUDModel(scale: CGFloat(scale))
            .build(snapshot, presentation: presentation, formatter: formatter)

        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [Self.wallpaper(0x3B3F58), Self.wallpaper(0x2A2F3F), Self.wallpaper(0x6B4E4A)],
                           startPoint: UnitPoint(x: 0.62, y: 0), endPoint: UnitPoint(x: 0.38, y: 1))

            if let model {
                let state = HUDContentView.renderState(for: model)
                PillCanvas(model: model)
                    .frame(width: state.size.width, height: state.size.height)
                    .background(Color(nsColor: HUDPalette.plainBackground).opacity(0.95),
                                in: .rect(cornerRadius: state.cornerRadius, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 10)
                    .padding(18)
            }
        }
        .frame(height: 150)
        .clipped()
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityHidden(true)
    }

    private static func wallpaper(_ hex: Int) -> Color {
        Color(.sRGB,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}

/// `HUDContentView` itself, hosted. No transitions: the preview jumps to each
/// new state, which is what a slider being dragged wants.
private struct PillCanvas: NSViewRepresentable {

    let model: HUDContentView.Model

    func makeNSView(context: Context) -> HUDContentView {
        let view = HUDContentView(frame: .zero)
        view.retarget(model)
        view.settle()
        return view
    }

    func updateNSView(_ view: HUDContentView, context: Context) {
        view.retarget(model)
        view.settle()
    }
}
