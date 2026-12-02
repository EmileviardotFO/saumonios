import SwiftUI

/// Root of the app: World, Basins, More. The screens come from data/app/manifest.json.
struct ContentView: View {
    @Environment(OutlookStore.self) private var store

    var body: some View {
        TabView {
            NavigationStack {
                OutlookScreen(screen: store.manifest.home)
                    .navigationDestination(for: Screen.self) { OutlookScreen(screen: $0) }
            }
            .tabItem { Label("World", systemImage: "globe.europe.africa.fill") }

            NavigationStack {
                BasinsList()
                    .navigationDestination(for: Screen.self) { OutlookScreen(screen: $0) }
            }
            .tabItem { Label("Basins", systemImage: "water.waves") }

            NavigationStack {
                MoreList()
                    .navigationDestination(for: Screen.self) { OutlookScreen(screen: $0) }
            }
            .tabItem { Label("More", systemImage: "square.grid.2x2.fill") }
        }
        .tint(.deep)
        .glassTabBar()
        .task { await store.refreshAll() }
    }
}

extension View {
    /// iOS 26+: Liquid Glass tab bar that shrinks when scrolling down, like the App Store.
    /// Older iOS versions keep the classic tab bar.
    @ViewBuilder func glassTabBar() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}

// MARK: - Basins

struct BasinsList: View {
    @Environment(OutlookStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(store.manifest.basins) { s in
                    NavigationLink(value: s) { ScreenCard(screen: s, outlook: store.outlook(s.id)) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle("Basins")
        .refreshable { await store.refreshAll() }
    }
}

/// A card with the screen's key figure, its unit and its change.
struct ScreenCard: View {
    let screen: Screen
    let outlook: Outlook?
    var icon: String? = nil

    var body: some View {
        let h = outlook?.headline
        let unit = Fmt.unit(in: h?.label ?? "")
        HStack(alignment: .center, spacing: 14) {
            if let icon {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(Color.deep)
                    .frame(width: 40, height: 40)
                    .background(Color.deep.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(screen.title).font(.title3.weight(.bold))
                if let label = h?.label {
                    Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if let v = h?.value {
                    Text(Fmt.value(v, unit: unit))
                        .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if let c = h?.change {
                    Text(Fmt.change(c))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Fmt.changeColor(c))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Fmt.changeColor(c).opacity(0.14), in: Capsule())
                }
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(18)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.cardStroke, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

// MARK: - More

struct MoreList: View {
    @Environment(OutlookStore.self) private var store

    private struct ScreenGroup: Identifiable {
        let id: String
        let screens: [Screen]
    }

    private var sections: [ScreenGroup] {
        var order: [String] = []
        var groups: [String: [Screen]] = [:]
        for s in store.manifest.more {
            let key = s.section ?? "Other"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(s)
        }
        return order.map { ScreenGroup(id: $0, screens: groups[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(sections) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.id).font(.headline).padding(.horizontal, 4)
                        ForEach(group.screens) { s in
                            NavigationLink(value: s) {
                                ScreenCard(screen: s, outlook: store.outlook(s.id), icon: s.icon)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if sections.isEmpty {
                    Text("Pull down to load the list of screens.")
                        .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 4)
                }
                AboutCard()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle("More")
        .refreshable { await store.refreshAll() }
    }
}

struct AboutCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About").font(.headline).padding(.horizontal, 4)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Forecasts and indicators of farmed Atlantic salmon supply, read from the public Salmon Outlook data. Figures marked as estimates are projections, not observations.")
                        .font(.callout)
                    Divider()
                    Link(destination: Source.site) {
                        Label("Website", systemImage: "safari")
                    }
                    Link(destination: URL(string: "https://github.com/EmileviardotFO/saumon")!) {
                        Label("Public data on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                .tint(.deep)
            }
        }
    }
}
