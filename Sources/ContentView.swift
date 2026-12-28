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
                    Text(Strings.noApps.text)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.apps) { app in
                    AppRow(app: app, model: model)
                }
                HStack {
                    Spacer()
                    Button(Strings.addApp.text) { model.chooseApp() }
                }
            } header: {
                Text(Strings.listHeader.text)
            } footer: {
                Text(Strings.listFooter.text)
            }

            Section {
                Toggle(Strings.openAtLogin.text, isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
                    .controlSize(.mini)
                    .toggleStyle(.switch)
                if let problem = model.loginProblem {
                    Text(problem).font(.callout).foregroundStyle(.secondary)
                }
            } footer: {
                Text(Strings.loginFooter.text)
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
                    Image(systemName: "arrow.forward")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Circle().fill(kind.color).frame(width: 6, height: 6)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement()
        .accessibilityLabel(Strings.picture.text)
    }
}

private struct AppRow: View {
    let app: ManagedApp
    @ObservedObject var model: Model

    @State private var confirmRemoval = false

    private var status: Model.Status? { model.status[app.bundleID] }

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
                    Text(RowPresentation.detail(status, enabled: app.enabled).text).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if status == .restarting {
                    ProgressView().controlSize(.small)
                } else if model.needsRestart(app) {
                    Button((status == .gaveUp ? Strings.tryAgain : .restart).text) { model.restart(app) }
                        .help(Strings.restartHelp.text(app.name))
                }
                Menu {
                    Toggle(Strings.manualRestartsOnly.text, isOn: Binding(
                        get: { app.manualRestartsOnly },
                        set: { model.setManualRestartsOnly($0, for: app) }
                    ))
                    Divider()
                    Button(Strings.showInFinder.text) { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                    Divider()
                    Button(Strings.removeFromList.text, role: .destructive) {
                        if RowPresentation.explainRemoval(status) {
                            confirmRemoval = true
                        } else {
                            model.remove(app)
                        }
                    }
                } label: {
                    // The title is what assistive tools read: a label set on the menu is not passed on.
                    Label(Strings.moreFor.text(app.name), systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .padding(.vertical, 2)
            // Only the switch is mini. And a form lines the switch up with the label's first line
            // of text, which is off center in a two line row, so offer the row's middle instead.
            .controlSize(.regular)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .alert(Strings.removeQuestion.text(app.name), isPresented: $confirmRemoval) {
            Button(Strings.cancel.text, role: .cancel) {}
            Button(Strings.removeFromList.text, role: .destructive) { model.remove(app) }
        } message: {
            Text(Strings.removalExplanation.text)
        }
    }
}
