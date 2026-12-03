import SwiftUI
import UserNotifications

/// Settings: which notifications to receive, a test for each, the latest alerts.
struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var center = AlertCenter.shared
    @State private var checking = false
    @State private var note: String? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    permissionRow
                } header: {
                    Text("Notifications")
                }

                Section {
                    ForEach(AlertKind.allCases) { k in
                        KindRow(kind: k, latest: center.latest(k)) {
                            Task {
                                let ok = await center.test(k)
                                note = ok ? "Test on its way: lock your iPhone to see it in 3 seconds."
                                          : "Notifications are off for Salmon Outlook. Allow them first."
                            }
                        }
                    }
                } header: {
                    Text("What you receive")
                } footer: {
                    Text("Switched off, a kind of alert is never shown. Nothing is sent to any server: the choice stays on this iPhone.")
                }

                Section {
                    HStack {
                        Label("Last check", systemImage: "clock")
                        Spacer()
                        Text(center.lastCheck.map { $0.formatted(.relative(presentation: .named)) } ?? "never")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        checking = true
                        Task {
                            let n = await center.check()
                            checking = false
                            note = n == 0 ? "Checked. No new alert." : "\(n) new alert\(n > 1 ? "s" : "") sent."
                        }
                    } label: {
                        HStack {
                            Label("Check now", systemImage: "arrow.clockwise")
                            if checking { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(checking)
                } header: {
                    Text("Checking")
                } footer: {
                    Text("For now, iOS wakes the app a few times a day to look for new alerts, so one can arrive a few hours after the news, and none arrives if you swipe the app away. With Apple push, planned later, alerts will arrive within minutes.")
                }

                if !center.alerts.isEmpty {
                    Section("Latest alerts") {
                        ForEach(center.alerts.prefix(12)) { a in
                            AlertRow(alert: a) { if let u = a.url.flatMap(URL.init(string:)) { openURL(u) } }
                        }
                    }
                }

                Section("About") {
                    Link(destination: Source.site) { Label("Open the website", systemImage: "safari") }
                    HStack {
                        Label("Data", systemImage: "externaldrive")
                        Spacer()
                        Text("Public files, GitHub").foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .task {
                await center.refreshAuthorization()
                if center.alerts.isEmpty { await center.check() }
            }
        }
    }

    @ViewBuilder private var permissionRow: some View {
        switch center.authorization {
        case .authorized, .provisional, .ephemeral:
            Label("Allowed on this iPhone", systemImage: "checkmark.circle.fill").foregroundStyle(Color.deep)
        case .denied:
            Button {
                if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
            } label: {
                Label("Turned off: open iOS Settings", systemImage: "bell.slash.fill")
            }
        default:
            Button {
                Task { await center.requestPermission() }
            } label: {
                Label("Allow notifications", systemImage: "bell.badge.fill")
            }
        }
    }
}

/// One kind of alert: a switch, what it covers, the latest one and a test button.
private struct KindRow: View {
    let kind: AlertKind
    let latest: AlertItem?
    let test: () -> Void
    @AppStorage private var on: Bool

    init(kind: AlertKind, latest: AlertItem?, test: @escaping () -> Void) {
        self.kind = kind
        self.latest = latest
        self.test = test
        _on = AppStorage(wrappedValue: true, kind.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $on) {
                Label {
                    Text(kind.title).font(.body.weight(.semibold))
                } icon: {
                    Image(systemName: kind.icon).foregroundStyle(Color.deep)
                }
            }
            Text(kind.detail).font(.footnote).foregroundStyle(.secondary)
            if let latest {
                Text("Latest: \(latest.title)").font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Button(action: test) {
                Label("Send a test", systemImage: "paperplane").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .disabled(!on)
        }
        .padding(.vertical, 4)
    }
}

private struct AlertRow: View {
    let alert: AlertItem
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: AlertKind(rawValue: alert.cat)?.icon ?? "bell")
                    .foregroundStyle(alert.cat == "supply" || alert.flash == true ? Color.orange : Color.deep)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(alert.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    if let b = alert.body, !b.isEmpty {
                        Text(b).font(.footnote).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.leading)
                    }
                    if let d = alert.when {
                        Text(d.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(alert.url == nil)
    }
}
