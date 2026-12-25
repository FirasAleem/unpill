import SwiftUI

struct ContentView: View {
    @ObservedObject var model: Model

    var body: some View {
        // A long list scrolls. A short one is shown whole, in a window that fits it.
        let long = model.apps.count > 8
        Form {
            Section {
                BeforeAndAfter()
            }

            Section {
                if model.apps.isEmpty {
                    Text("No apps yet. Add one to hide its pill.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.apps) { app in
                    AppRow(app: app, model: model)
                }
                HStack {
                    Spacer()
                    Button("Add App…") { model.chooseApp() }
                }
            } header: {
                Text("Hide the Pill For")
            } footer: {
                Text("While an app’s pill is hidden, macOS no longer names that app when it uses the microphone, camera or screen. The colored dot in the menu bar, or the green light beside a built in camera, still shows that something is in use, and Control Center lists it as System. You also lose the pill’s microphone mode menu for that app.")
            }

            Section {
                Toggle("Open at Login", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
                    .controlSize(.mini)
                    .toggleStyle(.switch)
                if let problem = model.loginProblem {
                    Text(problem).font(.callout).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Unpill keeps working after you close this window. An app on the list that opens the usual way is restarted once, right as it opens, so its pill stays hidden.")
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(!long)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: !long)
        .frame(height: long ? 640 : nil)
    }
}

/// The one picture in the window: each pill with its dot, and the dot that is left on its own.
private struct BeforeAndAfter: View {
    private struct Kind: Identifiable {
        let symbol: String
        let color: Color
        var id: String { symbol }
    }

    /// In the order macOS would line them up, with the microphone in the middle.
    private let kinds = [
        Kind(symbol: "video.fill", color: .green),
        Kind(symbol: "mic.fill", color: .orange),
        Kind(symbol: "rectangle.inset.filled.and.person.filled", color: .indigo),
    ]

    var body: some View {
        HStack(spacing: 34) {
            ForEach(kinds) { kind in
                // Before: the pill, drawn with its dot. After: the dot alone.
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        Image(systemName: kind.symbol).font(.system(size: 11, weight: .semibold))
                        Circle().frame(width: 6, height: 6)
                    }
                    .foregroundStyle(kind.color)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(.black, in: Capsule())
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Circle().fill(kind.color).frame(width: 6, height: 6)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement()
        .accessibilityLabel("Unpill removes the camera, microphone and screen sharing pills from the menu bar. Only the small colored dot is left.")
    }
}

private struct AppRow: View {
    let app: ManagedApp
    @ObservedObject var model: Model

    private var status: Model.Status { model.status[app.bundleID] ?? .notOpen }

    var body: some View {
        // The switch is the row, as in System Settings, so assistive tools read it as one control
        // named after the app. The other two controls sit in its label.
        Toggle(isOn: Binding(get: { app.enabled }, set: { model.setEnabled($0, for: app) })) {
            HStack(spacing: 10) {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if status == .restarting {
                    ProgressView().controlSize(.small)
                } else if model.needsRestart(app) {
                    Button(status == .gaveUp ? "Try Again" : "Restart") { model.restart(app) }
                        .help("Quit \(app.name) and open it again")
                }
                Menu {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                    Divider()
                    Button("Remove from List", role: .destructive) { model.remove(app) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More for \(app.name)")
            }
            .padding(.vertical, 2)
            // Only the switch is mini. And a form lines the switch up with the label's first line
            // of text, which is off center in a two line row, so offer the row's middle instead.
            .controlSize(.regular)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }

    private var detail: String {
        switch status {
        case .missing: return "Can’t find this app any more"
        case .restarting: return "Restarting…"
        case .gaveUp: return "Couldn’t open it without the pill"
        case .notOpen: return "Not open"
        case .pillHidden: return app.enabled ? "Pill hidden" : "Restart to show the pill again"
        case .pillShowing: return app.enabled ? "Restart to hide the pill" : "Pill showing"
        }
    }
}
