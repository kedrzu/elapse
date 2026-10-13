import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// WYKLUCZENIA: the applications whose running is a break.
///
/// A list rather than a column of `SettingsRow`s — each line is an app, not an
/// option, and has nothing to explain beyond the one sentence at the top.
struct ExcludedAppsCard: View {

    let settings: Settings
    var onChange: () -> Void

    /// The view the add menu drops from. Captured rather than looked up, so the
    /// menu opens under the button and not wherever the pointer happens to be.
    @State private var anchor = MenuAnchor.Holder()

    var body: some View {
        Card(icon: "coffee", title: SettingsStrings.Section.exclusions) {
            ListCaption(text: SettingsStrings.Exclusions.caption)

            if settings.excludedApps.isEmpty {
                ListEmptyLine(text: SettingsStrings.Exclusions.empty)
            } else {
                ForEach(settings.excludedApps, id: \.bundleID) { app in
                    row(app)
                }
            }

            HStack {
                addMenu
                Spacer(minLength: 0)
            }
            .padding(.horizontal, SettingsMetrics.rowPaddingH)
            .padding(.vertical, 10)
        }
    }

    private func row(_ app: ExcludedApp) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: Self.icon(for: app.bundleID, side: 20))
                .accessibilityHidden(true)
            Text(app.name)
                .font(SettingsFonts.rowTitle)
                .foregroundStyle(SettingsPalette.onGlass)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button(SettingsStrings.Exclusions.remove) { remove(app) }
                .buttonStyle(SettingsButtonStyle())
                .accessibilityLabel("\(SettingsStrings.Exclusions.remove) \(app.name)")
        }
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .contain)
    }

    /// A plain button that pops an `NSMenu`, not a SwiftUI `Menu`.
    ///
    /// The `NumberField` trick — a transparent `Menu` laid over a styled label —
    /// answered only on the menu's own intrinsic size, a sliver in the middle of
    /// the button, however large the frame around it. A `Button` takes clicks
    /// on its whole `contentShape`, and a menu built at the click also lists
    /// what is running *now*, with nothing to keep fresh in between.
    private var addMenu: some View {
        Button(action: showAddMenu) {
            HStack(spacing: 5) {
                Text(SettingsStrings.Exclusions.add)
                LucideIcon(name: "chevron-down", side: 11, tint: HUDPalette.secondaryLabel)
            }
        }
        .buttonStyle(SettingsButtonStyle())
        .background(MenuAnchor(holder: anchor))
    }

    private func showAddMenu() {
        let menu = NSMenu()
        let actions = MenuActions()
        let candidates = runningCandidates()
        for app in candidates {
            menu.addItem(actions.item(app.name, image: Self.icon(for: app.bundleID, side: 16)) {
                add(app)
            })
        }
        if !candidates.isEmpty { menu.addItem(.separator()) }
        menu.addItem(actions.item(SettingsStrings.Exclusions.other, image: nil, action: chooseFromDisk))
        anchor.popUp(menu, actions: actions)
    }

    // MARK: Actions

    private func add(_ app: ExcludedApp) {
        guard !settings.excludedBundleIDs.contains(app.bundleID) else { return }
        settings.excludedApps.append(app)
        onChange()
    }

    private func remove(_ app: ExcludedApp) {
        settings.excludedApps.removeAll { $0.bundleID == app.bundleID }
        onChange()
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let bundleID = Bundle(url: url)?.bundleIdentifier,
                  bundleID != Bundle.main.bundleIdentifier else { continue }
            add(ExcludedApp(bundleID: bundleID, name: Self.displayName(of: url)))
        }
    }

    /// Ordinary apps with a Dock presence, minus this one and the ones already
    /// on the list — menu bar utilities and background agents cannot be in
    /// front, so offering them would only lengthen the menu.
    private func runningCandidates() -> [ExcludedApp] {
        let taken = settings.excludedBundleIDs
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> ExcludedApp? in
                guard let id = app.bundleIdentifier,
                      id != Bundle.main.bundleIdentifier,
                      !taken.contains(id),
                      seen.insert(id).inserted else { return nil }
                let name = app.localizedName
                    ?? app.bundleURL.map(Self.displayName(of:))
                    ?? id
                return ExcludedApp(bundleID: id, name: name)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Icons and names

    private static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The app's own icon, or the generic application icon for one that has
    /// since been uninstalled. A copy, so resizing it does not reach into the
    /// workspace's shared image.
    private static func icon(for bundleID: String, side: CGFloat) -> NSImage {
        let workspace = NSWorkspace.shared
        let source = workspace.urlForApplication(withBundleIdentifier: bundleID)
            .map { workspace.icon(forFile: $0.path) }
            ?? workspace.icon(for: .applicationBundle)
        let image = source.copy() as? NSImage ?? source
        image.size = NSSize(width: side, height: side)
        return image
    }
}

/// The sentence that heads a settings list.
struct ListCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .font(SettingsFonts.rowDescription)
            .foregroundStyle(SettingsPalette.onGlass3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 10, leading: SettingsMetrics.rowPaddingH,
                                bottom: 10, trailing: SettingsMetrics.rowPaddingH))
            .overlay(alignment: .bottom) { Hairline() }
    }
}

/// What a settings list says in place of rows when it has none.
struct ListEmptyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(SettingsFonts.rowDescription)
            .foregroundStyle(SettingsPalette.onGlass2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsMetrics.rowPaddingH)
            .padding(.vertical, SettingsMetrics.rowPaddingV)
            .overlay(alignment: .bottom) { Hairline() }
    }
}

/// Hands the button's own `NSView` to the card, so the menu can drop from it.
struct MenuAnchor: NSViewRepresentable {

    /// A reference, so writing to it from `makeNSView` does not count as a
    /// state change mid-update.
    final class Holder {
        weak var view: NSView?

        /// Drops `menu` from under the button, or from the pointer if the
        /// button's view is not there.
        @MainActor
        func popUp(_ menu: NSMenu, actions: MenuActions) {
            // `NSMenuItem.target` is weak, and the menu outlives nothing past the
            // click: `popUp` tracks synchronously and fires the action before it
            // returns, so holding `actions` across the call is enough.
            withExtendedLifetime(actions) {
                if let view {
                    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 4 : -4),
                               in: view)
                } else {
                    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
                }
            }
        }
    }

    let holder: Holder

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        holder.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        holder.view = view
    }
}

/// Closures for `NSMenuItem`s, which only know target–action.
@MainActor
final class MenuActions: NSObject {

    private var actions: [() -> Void] = []

    func item(_ title: String, image: NSImage?, action: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
        item.target = self
        item.tag = actions.count
        item.image = image
        actions.append(action)
        return item
    }

    @objc private func run(_ sender: NSMenuItem) {
        actions[sender.tag]()
    }
}
