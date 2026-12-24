import SwiftUI

struct ContentView: View {
    @ObservedObject var model: Model

    var body: some View {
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
                Text("While an app’s pill is hidden, macOS no longer names that app when it uses the microphone, camera or screen. The colored dot still appears and Control Center lists the use as System. You also lose the pill’s microphone mode menu for that app.")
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
        .scrollDisabled(true)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The one picture in the window: what macOS shows now, and what is left once the pill is hidden.
private struct BeforeAndAfter: View {
    var body: some View {
        HStack(spacing: 14) {
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "mic.fill").font(.system(size: 11, weight: .semibold))
                Circle().frame(width: 6, height: 6)
            }
            .foregroundStyle(.orange)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(.black, in: Capsule())
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            Circle().fill(.orange).frame(width: 6, height: 6)
            Spacer()
        }
        .padding(.vertical, 6)
        .accessibilityElement()
        .accessibilityLabel("Unpill replaces the microphone pill in the menu bar with the small dot alone.")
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
                    Button("Restart") { model.restart(app) }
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
        .disabled(status == .missing)
    }

    private var detail: String {
        switch status {
        case .missing: return "This app is no longer where it was"
        case .restarting: return "Restarting…"
        case .failed: return "Couldn’t restart it without the pill"
        case .notOpen: return "Not open"
        case .pillHidden: return app.enabled ? "Pill hidden" : "Restart to show the pill again"
        case .pillShowing: return app.enabled ? "Restart to hide the pill" : "Pill showing"
        }
    }
}
